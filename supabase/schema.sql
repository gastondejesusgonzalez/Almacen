-- ============================================================
-- Sistema de Almacen — esquema Postgres/Supabase
-- Autenticacion propia por tabla + token de sesion (sin Supabase Auth),
-- expuesta solo via funciones RPC (SECURITY DEFINER). Las tablas base
-- tienen RLS activado sin policies, asi que PostgREST directo
-- (supabase.from(...)) no puede leerlas ni escribirlas: todo pasa por
-- las funciones rpc_* de mas abajo, igual que el backend PHP original
-- (require_login / require_role) pero corriendo dentro de Postgres.
--
-- Ejecutar completo en el SQL Editor de Supabase (una sola vez).
-- ============================================================

create extension if not exists pgcrypto;

-- ------------------------------------------------------------
-- Tipos
-- ------------------------------------------------------------
create type rol_usuario as enum ('Operador','Almacenista','Administrador');
create type tipo_movimiento as enum ('Entrada','Salida');
create type estado_movimiento as enum ('Activo','Cancelado');
create type catalogo_tipo as enum ('Producto','Usuario','Proveedor','Categoria','Unidad');
create type catalogo_accion as enum ('Creado','Editado','Cancelado','Reactivado','Eliminado');

-- ------------------------------------------------------------
-- Tablas
-- ------------------------------------------------------------
create table clinica_config (
  id        smallint primary key default 1 check (id = 1),
  nombre    varchar(150) not null default 'Clinica Dental Sonrisas',
  direccion varchar(255) not null default '',
  telefono  varchar(30)  not null default '',
  logo_url  varchar(500)
);
insert into clinica_config (id, nombre, direccion, telefono) values
  (1, 'Clinica Dental Sonrisas', 'Av. Reforma 456, Col. Centro, Puebla, Pue.', '222-555-0134');

create table usuarios (
  id            serial primary key,
  login         varchar(50)  not null unique,
  nombre        varchar(120) not null,
  rol           rol_usuario  not null,
  area          varchar(80)  not null,
  password_hash varchar(255) not null,
  activo        boolean      not null default true,
  created_at    timestamptz  not null default now(),
  updated_at    timestamptz  not null default now()
);

create table sesiones (
  token      uuid primary key default gen_random_uuid(),
  usuario_id int  not null references usuarios(id) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '12 hours')
);
create index idx_sesiones_usuario on sesiones(usuario_id);

create table categorias (
  id     serial primary key,
  nombre varchar(60) not null unique
);

create table unidades (
  id     serial primary key,
  nombre varchar(40) not null unique
);

create table proveedores (
  id            serial primary key,
  codigo        varchar(20)  not null unique,
  razon_social  varchar(150) not null,
  representante varchar(120),
  telefono      varchar(30),
  email         varchar(150),
  activo        boolean      not null default true,
  created_at    timestamptz  not null default now()
);

create table productos (
  id            serial primary key,
  codigo_barras varchar(30)  not null unique,
  descripcion   varchar(200) not null,
  categoria_id  int not null references categorias(id),
  unidad_id     int not null references unidades(id),
  ubicacion     varchar(100) not null default 'Almacen General',
  stock_min     int not null default 0,
  stock_max     int not null default 0,
  activo        boolean      not null default true,
  created_at    timestamptz  not null default now(),
  updated_at    timestamptz  not null default now()
);
create index idx_producto_desc on productos(descripcion);

create table movimientos (
  id             bigserial primary key,
  folio          varchar(20) not null,
  fecha          date not null,
  hora           time not null default current_time,
  tipo           tipo_movimiento not null,
  producto_id    int not null references productos(id),
  cantidad       int not null,
  usuario_id     int not null references usuarios(id),
  area           varchar(80) not null,
  proveedor_id   int references proveedores(id),
  costo_unitario numeric(10,2) not null default 0,
  estado         estado_movimiento not null default 'Activo',
  observaciones  varchar(255),
  created_at     timestamptz not null default now()
);
create index idx_mov_folio on movimientos(folio);
create index idx_mov_fecha on movimientos(fecha);
create index idx_mov_producto_fecha on movimientos(producto_id, fecha);
create index idx_mov_usuario on movimientos(usuario_id);

create table catalogo_log (
  id         bigserial primary key,
  fecha      timestamptz not null default now(),
  catalogo   catalogo_tipo not null,
  accion     catalogo_accion not null,
  detalle    varchar(255) not null,
  usuario_id int not null references usuarios(id)
);

create sequence folio_entrada_seq start 173;
create sequence folio_salida_seq start 237;

create or replace function set_updated_at() returns trigger
language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;
create trigger trg_usuarios_updated_at before update on usuarios
  for each row execute function set_updated_at();
create trigger trg_productos_updated_at before update on productos
  for each row execute function set_updated_at();

-- Inventario: SIEMPRE calculado (entradas - salidas), nunca capturado a mano
create view v_inventario as
select
  p.id, p.codigo_barras, p.descripcion, p.ubicacion, p.stock_min, p.stock_max, p.activo,
  coalesce(sum(case when m.tipo='Entrada' and m.estado='Activo' then m.cantidad else 0 end), 0)
    - coalesce(sum(case when m.tipo='Salida' and m.estado='Activo' then m.cantidad else 0 end), 0) as existencia
from productos p
left join movimientos m on m.producto_id = p.id
group by p.id;

-- Bloquear acceso directo via PostgREST: RLS activado, sin policies.
-- Todo el acceso pasa por las funciones rpc_* (SECURITY DEFINER) de abajo.
alter table clinica_config enable row level security;
alter table usuarios       enable row level security;
alter table sesiones       enable row level security;
alter table categorias     enable row level security;
alter table unidades       enable row level security;
alter table proveedores    enable row level security;
alter table productos      enable row level security;
alter table movimientos    enable row level security;
alter table catalogo_log   enable row level security;

revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;

-- ------------------------------------------------------------
-- Helpers internos (no se exponen a anon/authenticated)
-- ------------------------------------------------------------
create or replace function fn_session_user(p_token uuid)
returns table(usuario_id int, login varchar, nombre varchar, rol rol_usuario, area varchar)
language plpgsql security definer set search_path = public as $$
begin
  return query
    select u.id, u.login, u.nombre, u.rol, u.area
    from sesiones s join usuarios u on u.id = s.usuario_id
    where s.token = p_token and s.expires_at > now() and u.activo;
  if not found then
    raise exception 'No autenticado' using errcode = '28000';
  end if;
end;
$$;

create or replace function fn_require_role(p_token uuid, p_roles rol_usuario[])
returns table(usuario_id int, login varchar, nombre varchar, rol rol_usuario, area varchar)
language plpgsql security definer set search_path = public as $$
declare
  u record;
begin
  select * into u from fn_session_user(p_token);
  if not (u.rol = any(p_roles)) then
    raise exception 'No autorizado' using errcode = '42501';
  end if;
  return query select u.usuario_id, u.login, u.nombre, u.rol, u.area;
end;
$$;

create or replace function fn_log_catalogo(p_usuario_id int, p_catalogo catalogo_tipo, p_accion catalogo_accion, p_detalle text)
returns void language sql security definer set search_path = public as $$
  insert into catalogo_log (catalogo, accion, detalle, usuario_id) values (p_catalogo, p_accion, p_detalle, p_usuario_id);
$$;

create or replace function fn_next_folio(p_tipo tipo_movimiento)
returns text language sql security definer set search_path = public as $$
  select case when p_tipo = 'Entrada' then 'ENT-' || lpad(nextval('folio_entrada_seq')::text, 7, '0')
              else 'SAL-' || lpad(nextval('folio_salida_seq')::text, 7, '0') end;
$$;

revoke execute on function fn_session_user(uuid) from public;
revoke execute on function fn_require_role(uuid, rol_usuario[]) from public;
revoke execute on function fn_log_catalogo(int, catalogo_tipo, catalogo_accion, text) from public;
revoke execute on function fn_next_folio(tipo_movimiento) from public;

-- ------------------------------------------------------------
-- Autenticacion
-- ------------------------------------------------------------
create or replace function rpc_login(p_login text, p_password text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  row_usr usuarios%rowtype;
  v_token uuid;
begin
  select * into row_usr from usuarios where login = lower(trim(p_login));
  if not found then
    raise exception 'Usuario no encontrado' using errcode = '28000';
  end if;
  if not row_usr.activo then
    raise exception 'Este usuario esta deshabilitado' using errcode = '28000';
  end if;
  if row_usr.password_hash <> crypt(p_password, row_usr.password_hash) then
    raise exception 'Contrasena incorrecta' using errcode = '28000';
  end if;
  insert into sesiones (usuario_id) values (row_usr.id) returning token into v_token;
  return jsonb_build_object('token', v_token, 'user', jsonb_build_object(
    'id', row_usr.id, 'login', row_usr.login, 'nombre', row_usr.nombre, 'rol', row_usr.rol, 'area', row_usr.area));
end;
$$;

create or replace function rpc_logout(p_token uuid)
returns void language sql security definer set search_path = public as $$
  delete from sesiones where token = p_token;
$$;

create or replace function rpc_session_check(p_token uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare u record;
begin
  select * into u from fn_session_user(p_token);
  return jsonb_build_object('id', u.usuario_id, 'login', u.login, 'nombre', u.nombre, 'rol', u.rol, 'area', u.area);
exception when others then
  return null;
end;
$$;

-- ------------------------------------------------------------
-- Productos
-- ------------------------------------------------------------
create or replace function rpc_productos_list(p_token uuid, p_search text default '')
returns table(id int, codigo_barras varchar, descripcion varchar, categoria_id int, unidad_id int,
              ubicacion varchar, stock_min int, stock_max int, activo boolean, categoria varchar, unidad varchar)
language plpgsql security definer set search_path = public as $$
begin
  perform fn_session_user(p_token);
  return query
    select p.id, p.codigo_barras, p.descripcion, p.categoria_id, p.unidad_id, p.ubicacion, p.stock_min, p.stock_max, p.activo,
           c.nombre, u.nombre
    from productos p join categorias c on c.id = p.categoria_id join unidades u on u.id = p.unidad_id
    where p_search = '' or p.descripcion ilike '%'||p_search||'%' or p.codigo_barras ilike '%'||p_search||'%'
    order by p.descripcion;
end;
$$;

create or replace function rpc_producto_create(p_token uuid, p_desc text, p_categoria_id int, p_unidad_id int,
  p_ubicacion text, p_stock_min int, p_stock_max int, p_codigo_barras text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare u record; v_id int; v_codigo text;
begin
  u := fn_require_role(p_token, array['Almacenista','Administrador']::rol_usuario[]);
  v_codigo := coalesce(nullif(trim(p_codigo_barras), ''), '750' || lpad((floor(random()*10000000000))::text, 10, '0'));
  insert into productos (codigo_barras, descripcion, categoria_id, unidad_id, ubicacion, stock_min, stock_max)
    values (v_codigo, trim(p_desc), p_categoria_id, p_unidad_id, coalesce(nullif(trim(p_ubicacion), ''), 'Almacen General'), p_stock_min, p_stock_max)
    returning id into v_id;
  perform fn_log_catalogo(u.usuario_id, 'Producto', 'Creado', trim(p_desc));
  return jsonb_build_object('ok', true, 'id', v_id);
end;
$$;

create or replace function rpc_producto_update(p_token uuid, p_id int, p_desc text, p_categoria_id int, p_unidad_id int,
  p_ubicacion text, p_stock_min int, p_stock_max int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare u record;
begin
  u := fn_require_role(p_token, array['Almacenista','Administrador']::rol_usuario[]);
  update productos set descripcion = trim(p_desc), categoria_id = p_categoria_id, unidad_id = p_unidad_id,
    ubicacion = trim(p_ubicacion), stock_min = p_stock_min, stock_max = p_stock_max where id = p_id;
  perform fn_log_catalogo(u.usuario_id, 'Producto', 'Editado', trim(p_desc));
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function rpc_producto_toggle(p_token uuid, p_id int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare u record; row_p productos%rowtype; v_nuevo boolean;
begin
  u := fn_require_role(p_token, array['Almacenista','Administrador']::rol_usuario[]);
  select * into row_p from productos where id = p_id;
  if not found then raise exception 'Producto no encontrado'; end if;
  v_nuevo := not row_p.activo;
  update productos set activo = v_nuevo where id = p_id;
  perform fn_log_catalogo(u.usuario_id, 'Producto', case when v_nuevo then 'Reactivado' else 'Cancelado' end, row_p.descripcion);
  return jsonb_build_object('ok', true);
end;
$$;

-- ------------------------------------------------------------
-- Proveedores
-- ------------------------------------------------------------
create or replace function rpc_proveedores_list(p_token uuid, p_search text default '')
returns setof proveedores language plpgsql security definer set search_path = public as $$
begin
  perform fn_session_user(p_token);
  return query select * from proveedores
    where p_search = '' or razon_social ilike '%'||p_search||'%'
    order by razon_social;
end;
$$;

create or replace function rpc_proveedor_create(p_token uuid, p_razon_social text, p_representante text default '',
  p_telefono text default '', p_email text default '')
returns jsonb language plpgsql security definer set search_path = public as $$
declare u record; v_id int; v_n int; v_codigo text;
begin
  u := fn_require_role(p_token, array['Almacenista','Administrador']::rol_usuario[]);
  select count(*) + 1 into v_n from proveedores;
  v_codigo := 'PROV-' || lpad(v_n::text, 3, '0');
  insert into proveedores (codigo, razon_social, representante, telefono, email)
    values (v_codigo, trim(p_razon_social), trim(p_representante), trim(p_telefono), trim(p_email))
    returning id into v_id;
  perform fn_log_catalogo(u.usuario_id, 'Proveedor', 'Creado', trim(p_razon_social));
  return jsonb_build_object('ok', true, 'id', v_id);
end;
$$;

create or replace function rpc_proveedor_update(p_token uuid, p_id int, p_razon_social text, p_representante text,
  p_telefono text, p_email text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare u record;
begin
  u := fn_require_role(p_token, array['Almacenista','Administrador']::rol_usuario[]);
  update proveedores set razon_social = trim(p_razon_social), representante = trim(p_representante),
    telefono = trim(p_telefono), email = trim(p_email) where id = p_id;
  perform fn_log_catalogo(u.usuario_id, 'Proveedor', 'Editado', trim(p_razon_social));
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function rpc_proveedor_toggle(p_token uuid, p_id int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare u record; row_p proveedores%rowtype; v_nuevo boolean;
begin
  u := fn_require_role(p_token, array['Almacenista','Administrador']::rol_usuario[]);
  select * into row_p from proveedores where id = p_id;
  if not found then raise exception 'Proveedor no encontrado'; end if;
  v_nuevo := not row_p.activo;
  update proveedores set activo = v_nuevo where id = p_id;
  perform fn_log_catalogo(u.usuario_id, 'Proveedor', case when v_nuevo then 'Reactivado' else 'Cancelado' end, row_p.razon_social);
  return jsonb_build_object('ok', true);
end;
$$;

-- ------------------------------------------------------------
-- Categorias y unidades
-- ------------------------------------------------------------
create or replace function rpc_categorias_list(p_token uuid)
returns setof categorias language plpgsql security definer set search_path = public as $$
begin
  perform fn_session_user(p_token);
  return query select * from categorias order by nombre;
end;
$$;

create or replace function rpc_categoria_create(p_token uuid, p_nombre text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare u record;
begin
  u := fn_require_role(p_token, array['Almacenista','Administrador']::rol_usuario[]);
  if trim(p_nombre) = '' then raise exception 'Nombre requerido'; end if;
  insert into categorias (nombre) values (trim(p_nombre)) on conflict (nombre) do nothing;
  perform fn_log_catalogo(u.usuario_id, 'Categoria', 'Creado', trim(p_nombre));
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function rpc_categoria_delete(p_token uuid, p_id int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare u record; v_nombre text; v_en_uso int;
begin
  u := fn_require_role(p_token, array['Almacenista','Administrador']::rol_usuario[]);
  select count(*) into v_en_uso from productos where categoria_id = p_id;
  if v_en_uso > 0 then raise exception 'Hay productos usando esta categoria'; end if;
  select nombre into v_nombre from categorias where id = p_id;
  delete from categorias where id = p_id;
  perform fn_log_catalogo(u.usuario_id, 'Categoria', 'Eliminado', coalesce(v_nombre, ''));
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function rpc_unidades_list(p_token uuid)
returns setof unidades language plpgsql security definer set search_path = public as $$
begin
  perform fn_session_user(p_token);
  return query select * from unidades order by nombre;
end;
$$;

create or replace function rpc_unidad_create(p_token uuid, p_nombre text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare u record;
begin
  u := fn_require_role(p_token, array['Almacenista','Administrador']::rol_usuario[]);
  if trim(p_nombre) = '' then raise exception 'Nombre requerido'; end if;
  insert into unidades (nombre) values (trim(p_nombre)) on conflict (nombre) do nothing;
  perform fn_log_catalogo(u.usuario_id, 'Unidad', 'Creado', trim(p_nombre));
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function rpc_unidad_delete(p_token uuid, p_id int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare u record; v_nombre text; v_en_uso int;
begin
  u := fn_require_role(p_token, array['Almacenista','Administrador']::rol_usuario[]);
  select count(*) into v_en_uso from productos where unidad_id = p_id;
  if v_en_uso > 0 then raise exception 'Hay productos usando esta unidad'; end if;
  select nombre into v_nombre from unidades where id = p_id;
  delete from unidades where id = p_id;
  perform fn_log_catalogo(u.usuario_id, 'Unidad', 'Eliminado', coalesce(v_nombre, ''));
  return jsonb_build_object('ok', true);
end;
$$;

-- ------------------------------------------------------------
-- Usuarios (solo Administrador)
-- ------------------------------------------------------------
create or replace function rpc_usuarios_list(p_token uuid, p_search text default '')
returns table(id int, login varchar, nombre varchar, rol rol_usuario, area varchar, activo boolean)
language plpgsql security definer set search_path = public as $$
begin
  perform fn_require_role(p_token, array['Administrador']::rol_usuario[]);
  return query select u.id, u.login, u.nombre, u.rol, u.area, u.activo from usuarios u
    where p_search = '' or u.nombre ilike '%'||p_search||'%' order by u.nombre;
end;
$$;

create or replace function rpc_usuario_create(p_token uuid, p_login text, p_nombre text, p_rol rol_usuario,
  p_area text, p_password text default '12345')
returns jsonb language plpgsql security definer set search_path = public as $$
declare u record; v_id int;
begin
  u := fn_require_role(p_token, array['Administrador']::rol_usuario[]);
  insert into usuarios (login, nombre, rol, area, password_hash)
    values (lower(trim(p_login)), trim(p_nombre), p_rol, trim(p_area), crypt(coalesce(nullif(p_password,''),'12345'), gen_salt('bf')))
    returning id into v_id;
  perform fn_log_catalogo(u.usuario_id, 'Usuario', 'Creado', trim(p_nombre));
  return jsonb_build_object('ok', true, 'id', v_id);
end;
$$;

create or replace function rpc_usuario_update(p_token uuid, p_id int, p_nombre text, p_rol rol_usuario, p_area text,
  p_password text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare u record;
begin
  u := fn_require_role(p_token, array['Administrador']::rol_usuario[]);
  if p_password is not null and trim(p_password) <> '' then
    update usuarios set nombre = trim(p_nombre), rol = p_rol, area = trim(p_area),
      password_hash = crypt(p_password, gen_salt('bf')) where id = p_id;
  else
    update usuarios set nombre = trim(p_nombre), rol = p_rol, area = trim(p_area) where id = p_id;
  end if;
  perform fn_log_catalogo(u.usuario_id, 'Usuario', 'Editado', trim(p_nombre));
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function rpc_usuario_toggle(p_token uuid, p_id int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare u record; row_u usuarios%rowtype; v_nuevo boolean;
begin
  u := fn_require_role(p_token, array['Administrador']::rol_usuario[]);
  select * into row_u from usuarios where id = p_id;
  if not found then raise exception 'Usuario no encontrado'; end if;
  v_nuevo := not row_u.activo;
  update usuarios set activo = v_nuevo where id = p_id;
  perform fn_log_catalogo(u.usuario_id, 'Usuario', case when v_nuevo then 'Reactivado' else 'Cancelado' end, row_u.nombre);
  return jsonb_build_object('ok', true);
end;
$$;

-- ------------------------------------------------------------
-- Inventario (siempre calculado, GET solamente)
-- ------------------------------------------------------------
create or replace function rpc_inventario_list(p_token uuid, p_search text default '')
returns table(id int, codigo_barras varchar, descripcion varchar, ubicacion varchar, stock_min int, stock_max int,
              existencia bigint, estado text)
language plpgsql security definer set search_path = public as $$
begin
  perform fn_session_user(p_token);
  return query
    select v.id, v.codigo_barras, v.descripcion, v.ubicacion, v.stock_min, v.stock_max, v.existencia,
      case
        when v.existencia <= v.stock_min then 'PEDIR'
        when v.existencia <= v.stock_min * 1.3 then 'BAJO'
        when v.existencia > v.stock_max then 'EXCEDIDO'
        else 'OK'
      end
    from v_inventario v
    where v.activo and (p_search = '' or v.descripcion ilike '%'||p_search||'%' or v.codigo_barras ilike '%'||p_search||'%')
    order by v.descripcion;
end;
$$;

-- ------------------------------------------------------------
-- Movimientos
-- ------------------------------------------------------------
create or replace function rpc_movimientos_list(p_token uuid, p_desde date default null, p_hasta date default null,
  p_search text default '')
returns table(id bigint, folio varchar, fecha date, tipo tipo_movimiento, codigo_barras varchar, descripcion varchar,
              cantidad int, usuario_nombre varchar, area varchar, proveedor varchar, costo_unitario numeric, estado estado_movimiento)
language plpgsql security definer set search_path = public as $$
begin
  perform fn_session_user(p_token);
  return query
    select m.id, m.folio, m.fecha, m.tipo, p.codigo_barras, p.descripcion, m.cantidad, u.nombre, m.area,
           pr.razon_social, m.costo_unitario, m.estado
    from movimientos m
      join productos p on p.id = m.producto_id
      join usuarios u on u.id = m.usuario_id
      left join proveedores pr on pr.id = m.proveedor_id
    where (p_desde is null or m.fecha >= p_desde)
      and (p_hasta is null or m.fecha <= p_hasta)
      and (p_search = '' or m.folio ilike '%'||p_search||'%' or p.codigo_barras ilike '%'||p_search||'%'
           or p.descripcion ilike '%'||p_search||'%' or u.nombre ilike '%'||p_search||'%')
    order by m.fecha desc, m.id desc
    limit 500;
end;
$$;

create or replace function rpc_movimiento_registrar(p_token uuid, p_tipo tipo_movimiento, p_items jsonb, p_proveedor_id int default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  u record;
  v_folio text;
  v_fecha date := current_date;
  it jsonb;
  v_producto_id int;
  v_cantidad int;
  v_costo numeric;
  v_existencia bigint;
begin
  u := fn_session_user(p_token);
  if p_tipo = 'Entrada' then
    u := fn_require_role(p_token, array['Almacenista','Administrador']::rol_usuario[]);
  end if;
  if p_items is null or jsonb_array_length(p_items) = 0 then
    raise exception 'Datos incompletos';
  end if;

  v_folio := fn_next_folio(p_tipo);

  for it in select * from jsonb_array_elements(p_items) loop
    v_producto_id := (it->>'producto_id')::int;
    v_cantidad := (it->>'cantidad')::int;
    v_costo := coalesce((it->>'costo_unitario')::numeric, 0);
    if v_producto_id is null or v_cantidad is null or v_cantidad <= 0 then
      raise exception 'Producto o cantidad invalida';
    end if;

    if p_tipo = 'Salida' then
      select existencia into v_existencia from v_inventario where id = v_producto_id;
      if v_cantidad > coalesce(v_existencia, 0) then
        raise exception 'Existencia insuficiente (disponible: %)', coalesce(v_existencia, 0);
      end if;
    end if;

    insert into movimientos (folio, fecha, tipo, producto_id, cantidad, usuario_id, area, proveedor_id, costo_unitario, estado)
      values (v_folio, v_fecha, p_tipo, v_producto_id, v_cantidad, u.usuario_id, u.area,
              case when p_tipo = 'Entrada' then p_proveedor_id else null end, v_costo, 'Activo');
  end loop;

  return jsonb_build_object('ok', true, 'folio', v_folio);
end;
$$;

create or replace function rpc_movimiento_cancelar(p_token uuid, p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform fn_require_role(p_token, array['Almacenista','Administrador']::rol_usuario[]);
  update movimientos set estado = 'Cancelado' where id = p_id;
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function rpc_movimiento_reactivar(p_token uuid, p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform fn_require_role(p_token, array['Almacenista','Administrador']::rol_usuario[]);
  update movimientos set estado = 'Activo' where id = p_id;
  return jsonb_build_object('ok', true);
end;
$$;

-- ------------------------------------------------------------
-- Reportes (solo Almacenista/Administrador)
-- ------------------------------------------------------------
create or replace function rpc_reportes(p_token uuid, p_desde date default null, p_hasta date default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_salidas numeric; v_entradas numeric; v_costo_entradas numeric; v_cancelados int; v_valor_inv numeric;
  v_por_usuario jsonb; v_por_area jsonb; v_por_proveedor jsonb; v_top_productos jsonb;
begin
  perform fn_require_role(p_token, array['Almacenista','Administrador']::rol_usuario[]);

  select coalesce(sum(case when tipo='Salida' then cantidad else 0 end), 0),
         coalesce(sum(case when tipo='Entrada' then cantidad else 0 end), 0),
         coalesce(sum(case when tipo='Entrada' then cantidad*costo_unitario else 0 end), 0)
    into v_salidas, v_entradas, v_costo_entradas
    from movimientos m
    where m.estado = 'Activo' and (p_desde is null or m.fecha >= p_desde) and (p_hasta is null or m.fecha <= p_hasta);

  select count(*) into v_cancelados from movimientos m
    where m.estado = 'Cancelado' and (p_desde is null or m.fecha >= p_desde) and (p_hasta is null or m.fecha <= p_hasta);

  select coalesce(jsonb_agg(jsonb_build_object('label', label, 'value', value)), '[]'::jsonb) into v_por_usuario from (
    select u.nombre as label, sum(m.cantidad) as value from movimientos m join usuarios u on u.id = m.usuario_id
      where m.estado = 'Activo' and m.tipo = 'Salida'
        and (p_desde is null or m.fecha >= p_desde) and (p_hasta is null or m.fecha <= p_hasta)
      group by u.nombre order by value desc
  ) t;

  select coalesce(jsonb_agg(jsonb_build_object('label', label, 'value', value)), '[]'::jsonb) into v_por_area from (
    select m.area as label, sum(m.cantidad) as value from movimientos m
      where m.estado = 'Activo' and m.tipo = 'Salida'
        and (p_desde is null or m.fecha >= p_desde) and (p_hasta is null or m.fecha <= p_hasta)
      group by m.area order by value desc
  ) t;

  select coalesce(jsonb_agg(jsonb_build_object('label', label, 'value', value)), '[]'::jsonb) into v_por_proveedor from (
    select pr.razon_social as label, sum(m.cantidad*m.costo_unitario) as value from movimientos m
      join proveedores pr on pr.id = m.proveedor_id
      where m.estado = 'Activo' and m.tipo = 'Entrada'
        and (p_desde is null or m.fecha >= p_desde) and (p_hasta is null or m.fecha <= p_hasta)
      group by pr.razon_social order by value desc
  ) t;

  select coalesce(jsonb_agg(jsonb_build_object('label', label, 'value', value)), '[]'::jsonb) into v_top_productos from (
    select p.descripcion as label, sum(m.cantidad) as value from movimientos m
      join productos p on p.id = m.producto_id
      where m.estado = 'Activo' and m.tipo = 'Salida'
        and (p_desde is null or m.fecha >= p_desde) and (p_hasta is null or m.fecha <= p_hasta)
      group by p.descripcion order by value desc limit 5
  ) t;

  select coalesce(sum(v.existencia * coalesce(costos.avg_costo, 0)), 0) into v_valor_inv
    from v_inventario v
    left join (
      select producto_id, sum(cantidad*costo_unitario) / nullif(sum(cantidad), 0) as avg_costo
      from movimientos where tipo = 'Entrada' and estado = 'Activo' group by producto_id
    ) costos on costos.producto_id = v.id
    where v.activo;

  return jsonb_build_object(
    'kpi_salidas', v_salidas, 'kpi_entradas', v_entradas, 'kpi_costo_entradas', v_costo_entradas,
    'kpi_cancelados', v_cancelados, 'kpi_valor_inventario', v_valor_inv,
    'salidas_por_usuario', v_por_usuario, 'salidas_por_area', v_por_area,
    'entradas_por_proveedor', v_por_proveedor, 'top_productos', v_top_productos
  );
end;
$$;

-- ------------------------------------------------------------
-- Auditoria de catalogos y datos de la clinica
-- ------------------------------------------------------------
create or replace function rpc_catalogo_log_list(p_token uuid)
returns table(id bigint, fecha timestamptz, catalogo catalogo_tipo, accion catalogo_accion, detalle varchar, usuario_nombre varchar)
language plpgsql security definer set search_path = public as $$
begin
  perform fn_require_role(p_token, array['Almacenista','Administrador']::rol_usuario[]);
  return query
    select l.id, l.fecha, l.catalogo, l.accion, l.detalle, u.nombre
    from catalogo_log l join usuarios u on u.id = l.usuario_id
    order by l.fecha desc limit 300;
end;
$$;

create or replace function rpc_clinica_get(p_token uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare row_c clinica_config%rowtype;
begin
  perform fn_session_user(p_token);
  select * into row_c from clinica_config where id = 1;
  return jsonb_build_object('nombre', row_c.nombre, 'direccion', row_c.direccion, 'telefono', row_c.telefono, 'logo_url', row_c.logo_url);
end;
$$;

create or replace function rpc_clinica_update(p_token uuid, p_nombre text, p_direccion text, p_telefono text, p_logo_url text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform fn_require_role(p_token, array['Administrador']::rol_usuario[]);
  update clinica_config set nombre = trim(p_nombre), direccion = trim(p_direccion), telefono = trim(p_telefono), logo_url = p_logo_url
    where id = 1;
  return jsonb_build_object('ok', true);
end;
$$;

-- ------------------------------------------------------------
-- Permisos: solo las funciones rpc_* quedan ejecutables por el
-- cliente (anon key). Todo lo demas (tablas, funciones fn_*) esta
-- bloqueado por el REVOKE ALL / RLS de mas arriba.
-- ------------------------------------------------------------
grant usage on schema public to anon, authenticated;
revoke execute on all functions in schema public from public;

do $$
declare f record;
begin
  for f in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname like 'rpc\_%'
  loop
    execute format('grant execute on function %s to anon, authenticated', f.sig);
  end loop;
end;
$$;
-- ------------------------------------------------------------

-- Datos semilla (catalogo de demo + usuarios de prueba)

-- ------------------------------------------------------------

insert into categorias (nombre) values
  ('Material'),
  ('Pieza')
  on conflict (nombre) do nothing;

insert into unidades (nombre) values
  ('Jeringa'),
  ('Paquete'),
  ('Frasco'),
  ('Kg'),
  ('Bolsa'),
  ('Pieza'),
  ('Litro'),
  ('Rollo'),
  ('Caja'),
  ('Tubo')
  on conflict (nombre) do nothing;

insert into usuarios (login, nombre, rol, area, password_hash, activo) values
  ('carlos', 'Carlos Ramirez', 'Almacenista', 'Almacen', crypt('12345', gen_salt('bf')), true),
  ('luis', 'Luis Perez', 'Administrador', 'Administracion', crypt('12345', gen_salt('bf')), true),
  ('ana', 'Ana Torres', 'Operador', 'Clinica', crypt('12345', gen_salt('bf')), true),
  ('pedro', 'Pedro Gomez', 'Operador', 'Recepcion', crypt('12345', gen_salt('bf')), true),
  ('sofia', 'Sofia Martinez', 'Operador', 'Clinica', crypt('12345', gen_salt('bf')), true),
  ('jorge', 'Jorge Herrera', 'Operador', 'Clinica', crypt('12345', gen_salt('bf')), true),
  ('miriam', 'Miriam Castillo', 'Operador', 'Clinica', crypt('12345', gen_salt('bf')), true),
  ('lalo', 'Lalo', 'Almacenista', 'Almacen', crypt('123', gen_salt('bf')), true),
  ('gaston', 'Gaston', 'Operador', 'Clinica', crypt('123', gen_salt('bf')), true)
  on conflict (login) do nothing;

insert into proveedores (codigo, razon_social, representante, telefono, email, activo) values
  ('PROV-001', 'Amaredent SA de CV', 'Roberto Amaro', '222-111-2233', 'ventas@amaredent.com', true),
  ('PROV-002', 'Distribuidora Dental del Sur', 'Marco Solis', '222-444-5566', 'contacto@ddsur.com', true),
  ('PROV-003', 'Dentisum Insumos SA de CV', 'Patricia Nava', '222-555-1010', 'ventas@dentisum.com', true),
  ('PROV-004', 'Proveedora Dental Puebla', 'Hector Salgado', '222-333-8899', 'pedidos@pdpuebla.com', true),
  ('PROV-005', 'Suministros Odontologicos del Centro', 'Karla Vidal', '222-777-4433', 'contacto@sodc.com', true),
  ('PROV-006', 'Dental Import de Mexico SA de CV', 'Fernando Ibarra', '222-666-2211', 'ventas@dentalimport.mx', true),
  ('PROV-007', 'Grupo Dental Higiene y Salud', 'Monica Reyes', '222-888-5544', 'info@gdhs.com', true),
  ('PROV-008', 'Comercializadora Dental Azteca', 'Ivan Cortes', '222-222-9987', 'ventas@dentalazteca.com', true)
  on conflict (codigo) do nothing;

insert into productos (codigo_barras, descripcion, categoria_id, unidad_id, ubicacion, stock_min, stock_max, activo) values
  ('7500000001000', 'ACETATO .020 REGULAR', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 7, 28, true),
  ('7500000001007', 'ACETATO RIGIDO #40', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Paquete'), 'Almacen General', 12, 48, true),
  ('7500000001014', 'ACETATO RIGIDO #60', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 3, 18, true),
  ('7500000001021', 'ACETATO RIGIDO #80', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Frasco'), 'Almacen General', 8, 24, true),
  ('7500000001028', 'ACETATOS BLANDOS', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Kg'), 'Almacen General', 3, 15, true),
  ('7500000001035', 'ACIDO FLUORIDRICO', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Frasco'), 'Almacen General', 7, 21, true),
  ('7500000001042', 'ACIDO GRABADOR (FOSFORICO)', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Bolsa'), 'Almacen General', 7, 35, true),
  ('7500000001049', 'ACRILICO A1', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 4, 12, true),
  ('7500000001056', 'ACRILICO A2', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 9, 54, true),
  ('7500000001063', 'ACRILICO A3', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 3, 12, true),
  ('7500000001070', 'ACRILICO A3.5', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 6, 24, true),
  ('7500000001077', 'ACRILICO A4', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 9, 45, true),
  ('7500000001084', 'ACRILICO B1', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 7, 28, true),
  ('7500000001091', 'ACRILICO B2', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 7, 28, true),
  ('7500000001098', 'ACRILICO B3', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 6, 30, true),
  ('7500000001105', 'ACRILICO B4', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 7, 35, true),
  ('7500000001112', 'ACRILICO C1', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 6, 18, true),
  ('7500000001119', 'ACRILICO C2', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 3, 18, true),
  ('7500000001126', 'ACRILICO C3', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 10, 30, true),
  ('7500000001133', 'ACRILICO C4', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 8, 40, true),
  ('7500000001140', 'ACRILICO D2', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 7, 21, true),
  ('7500000001147', 'ACRILICO D3', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 9, 36, true),
  ('7500000001154', 'ACRILICO D4', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 5, 20, true),
  ('7500000001161', 'ADHESIVO PARA MATERIAL DE IMPRESION', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 15, 60, true),
  ('7500000001168', 'AGUJA DENTAL CORTA', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Litro'), 'Almacen General', 4, 12, true),
  ('7500000001175', 'AGUJA DENTAL LARGA', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 4, 16, true),
  ('7500000001182', 'ALCOHOL', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Litro'), 'Almacen General', 2, 8, true),
  ('7500000001189', 'ALGINATO', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Frasco'), 'Almacen General', 4, 16, true),
  ('7500000001196', 'ALGODON', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Rollo'), 'Almacen General', 12, 60, true),
  ('7500000001203', 'AMALGAMA', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Bolsa'), 'Almacen General', 10, 40, true),
  ('7500000001210', 'ANESTESICO CON VASOCONSTRICTOR', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 10, 60, true),
  ('7500000001217', 'ANESTESICO SIN VASOCONSTRICTOR', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 6, 30, true),
  ('7500000001224', 'ANESTESICO TOPICO EN GEL', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 5, 25, true),
  ('7500000001231', 'ANESTESICO TOPICO EN SPRAY', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 4, 12, true),
  ('7500000001238', 'ARCOS DE ORTODONCIA', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 9, 54, true),
  ('7500000001245', 'BANDA CELULOIDE', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 15, 75, true),
  ('7500000001252', 'BANDA MATRIZ', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 16, 112, true),
  ('7500000001259', 'BANDAS', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 16, 64, true),
  ('7500000001266', 'BARNIZ DE COPAL', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Paquete'), 'Almacen General', 8, 40, true),
  ('7500000001273', 'BARRERA GINGIVAL', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Paquete'), 'Almacen General', 8, 24, true),
  ('7500000001280', 'BLANCO DE ESPANA', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Kg'), 'Almacen General', 6, 30, true),
  ('7500000001287', 'BLANQUEAMIENTO DENTAL', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Litro'), 'Almacen General', 2, 8, true),
  ('7500000001294', 'BOLSAS DESECHABLES ROJA', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Caja'), 'Almacen General', 8, 32, true),
  ('7500000001301', 'BOLSAS PARA ESTERILIZAR', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Caja'), 'Almacen General', 10, 30, true),
  ('7500000001308', 'BRACKETS', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 17, 68, true),
  ('7500000001315', 'CADENAS', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 9, 36, true),
  ('7500000001322', 'CAJAS PORTA GUARDAS', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Caja'), 'Almacen General', 9, 36, true),
  ('7500000001329', 'CAMPOS', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Caja'), 'Almacen General', 9, 27, true),
  ('7500000001336', 'CANULAS', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 10, 60, true),
  ('7500000001343', 'CEMENTO DE HIDROXIDO DE CALCIO', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Kg'), 'Almacen General', 6, 18, true),
  ('7500000001350', 'CEMENTO DE OXIDO DE ZINC SIN EUGENOL', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Litro'), 'Almacen General', 6, 18, true),
  ('7500000001357', 'CEMENTO DE POLICARBOXILATO', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 8, 32, true),
  ('7500000001364', 'CEMENTO IONOMERO DE VIDRIO', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 3, 9, true),
  ('7500000001371', 'CEMENTO MTA', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 3, 18, true),
  ('7500000001378', 'CEMENTO QUIRURGICO', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 4, 16, true),
  ('7500000001385', 'CEMENTO RESINOSO', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 10, 50, true),
  ('7500000001392', 'CEMENTO SEALAPEX', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 5, 30, true),
  ('7500000001399', 'CEPILLOS PARA PROFILAXIS', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Paquete'), 'Almacen General', 5, 25, true),
  ('7500000001406', 'CERA EXTRA DURA', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Rollo'), 'Almacen General', 6, 18, true),
  ('7500000001413', 'CERA PARA ORTODONCIA', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Frasco'), 'Almacen General', 6, 24, true),
  ('7500000001420', 'CLOREXIDINA', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Tubo'), 'Almacen General', 8, 32, true),
  ('7500000001427', 'CLORURO DE ETILO', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Litro'), 'Almacen General', 4, 16, true),
  ('7500000001434', 'CONOS PARA PROFILAXIS', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Kg'), 'Almacen General', 6, 30, true),
  ('7500000001441', 'CUBREBOCAS', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Caja'), 'Almacen General', 10, 30, true),
  ('7500000001448', 'CUCHARILLA PARA FLUOR', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Kg'), 'Almacen General', 8, 40, true),
  ('7500000001455', 'CUNAS', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Kg'), 'Almacen General', 7, 21, true),
  ('7500000001462', 'DESMANCHADOR DE FLUOROSIS', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Caja'), 'Almacen General', 10, 30, true),
  ('7500000001469', 'DIQUE DE HULE', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Rollo'), 'Almacen General', 5, 20, true),
  ('7500000001476', 'DISCO SOFLEX', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Frasco'), 'Almacen General', 3, 12, true),
  ('7500000001483', 'DISCOS DE LIJA', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Litro'), 'Almacen General', 5, 25, true),
  ('7500000001490', 'DURALAY', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Caja'), 'Almacen General', 9, 36, true),
  ('7500000001497', 'ENJUAGUE BUCAL', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Kg'), 'Almacen General', 6, 24, true),
  ('7500000001504', 'ESPEJOS DE REPUESTO', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 8, 32, true),
  ('7500000001511', 'EUGENOL', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Litro'), 'Almacen General', 4, 20, true),
  ('7500000001518', 'EYECTORES', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 19, 133, true),
  ('7500000001525', 'FIJADOR DE RADIOGRAFIAS', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Paquete'), 'Almacen General', 13, 39, true),
  ('7500000001532', 'FLUORURO', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Paquete'), 'Almacen General', 15, 60, true),
  ('7500000001539', 'FORMOL', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Litro'), 'Almacen General', 5, 25, true),
  ('7500000001546', 'FRESAS DE CARBURO', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 13, 52, true),
  ('7500000001553', 'FRESAS DE DIAMANTE', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 16, 80, true),
  ('7500000001560', 'GASAS', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Rollo'), 'Almacen General', 8, 24, true),
  ('7500000001567', 'GUANTES DE LATEX', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Caja'), 'Almacen General', 4, 12, true),
  ('7500000001574', 'GUANTES DE NITRILO', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Caja'), 'Almacen General', 10, 30, true),
  ('7500000001581', 'HILO DENTAL', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Rollo'), 'Almacen General', 12, 36, true),
  ('7500000001588', 'HILO RETRACTOR 0', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Paquete'), 'Almacen General', 7, 35, true),
  ('7500000001595', 'HILO RETRACTOR 00', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Paquete'), 'Almacen General', 12, 60, true),
  ('7500000001602', 'HILO RETRACTOR 000', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Bolsa'), 'Almacen General', 12, 48, true),
  ('7500000001609', 'HIPOCLORITO DE SODIO', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 9, 45, true),
  ('7500000001616', 'HOJA DE BISTURI', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 20, 120, true),
  ('7500000001623', 'ISODINE', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 11, 77, true),
  ('7500000001630', 'ISOPOS', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 20, 120, true),
  ('7500000001637', 'JELTRATE', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Bolsa'), 'Almacen General', 5, 15, true),
  ('7500000001644', 'JERINGA HIPODERMICA', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Litro'), 'Almacen General', 6, 18, true),
  ('7500000001651', 'LIGADURA METALICA', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 15, 60, true),
  ('7500000001658', 'LIMAS FLEXOFILE', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 10, 60, true),
  ('7500000001665', 'LIMAS TIPO HEDSTROM', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 9, 63, true),
  ('7500000001672', 'LIMAS TIPO K', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 19, 133, true),
  ('7500000001679', 'LOSETAS DE PAPEL', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Jeringa'), 'Almacen General', 4, 16, true),
  ('7500000001686', 'MICROBRUSH', (select id from categorias where nombre = 'Material'), (select id from unidades where nombre = 'Paquete'), 'Almacen General', 6, 18, true),
  ('7500000001693', 'MODULOS ELASTICOS', (select id from categorias where nombre = 'Pieza'), (select id from unidades where nombre = 'Pieza'), 'Almacen General', 20, 120, true)
  on conflict (codigo_barras) do nothing;

insert into movimientos (folio, fecha, tipo, producto_id, cantidad, usuario_id, area, proveedor_id, costo_unitario, estado) values

  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001000'), 28, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001007'), 46, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001014'), 4, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001021'), 11, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001028'), 20, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001035'), 15, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001042'), 6, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001049'), 11, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001056'), 44, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001063'), 4, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001070'), 14, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001077'), 11, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001084'), 9, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001091'), 21, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001098'), 7, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001105'), 17, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001112'), 11, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001119'), 13, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001126'), 20, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001133'), 9, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001140'), 9, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001147'), 25, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001154'), 11, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001161'), 48, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001168'), 8, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001175'), 10, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001182'), 2, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001189'), 15, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001196'), 13, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001203'), 27, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001210'), 57, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001217'), 19, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001224'), 23, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001231'), 5, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001238'), 22, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001245'), 19, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001252'), 121, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001259'), 36, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001266'), 7, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001273'), 17, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001280'), 30, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001287'), 4, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001294'), 12, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001301'), 28, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001308'), 37, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001315'), 7, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001322'), 4, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001329'), 10, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001336'), 28, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001343'), 10, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001350'), 7, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001357'), 11, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001364'), 1, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001371'), 4, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001378'), 11, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001385'), 19, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001392'), 19, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001399'), 9, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001406'), 7, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001413'), 17, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001420'), 5, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001427'), 16, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001434'), 16, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001441'), 30, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001448'), 12, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001455'), 10, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001462'), 28, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001469'), 3, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001476'), 4, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001483'), 28, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001490'), 16, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001497'), 1, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001504'), 9, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001511'), 14, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001518'), 156, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001525'), 15, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001532'), 3, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001539'), 22, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001546'), 16, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001553'), 35, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001560'), 24, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001567'), 5, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001574'), 11, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001581'), 36, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001588'), 46, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001595'), 53, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001602'), 33, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001609'), 58, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001616'), 13, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001623'), 27, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001630'), 25, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001637'), 13, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001644'), 15, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001651'), 35, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001658'), 11, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001665'), 56, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001672'), 25, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001679'), 5, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001686'), 10, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo'),
  ('ENT-INICIAL', '2024-12-01', 'Entrada', (select id from productos where codigo_barras = '7500000001693'), 32, (select id from usuarios where login = 'lalo'), 'Almacen', NULL, 0, 'Activo');

insert into movimientos (folio, fecha, tipo, producto_id, cantidad, usuario_id, area, proveedor_id, costo_unitario, estado) values

  ('ENT-0000122', '2025-01-05', 'Entrada', (select id from productos where codigo_barras = '7500000001497'), 71, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 20, 'Activo'),
  ('ENT-0000062', '2025-01-06', 'Entrada', (select id from productos where codigo_barras = '7500000001245'), 28, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 41, 'Activo'),
  ('ENT-0000157', '2025-01-06', 'Entrada', (select id from productos where codigo_barras = '7500000001623'), 73, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 73, 'Activo'),
  ('ENT-0000054', '2025-01-07', 'Entrada', (select id from productos where codigo_barras = '7500000001210'), 32, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 136, 'Activo'),
  ('ENT-0000135', '2025-01-09', 'Entrada', (select id from productos where codigo_barras = '7500000001546'), 30, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Amaredent SA de CV'), 19, 'Activo'),
  ('ENT-0000041', '2025-01-10', 'Entrada', (select id from productos where codigo_barras = '7500000001154'), 33, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 58, 'Activo'),
  ('ENT-0000022', '2025-01-11', 'Entrada', (select id from productos where codigo_barras = '7500000001091'), 46, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 30, 'Activo'),
  ('ENT-0000072', '2025-01-11', 'Entrada', (select id from productos where codigo_barras = '7500000001287'), 88, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Suministros Odontologicos del Centro'), 50, 'Activo'),
  ('ENT-0000046', '2025-01-12', 'Entrada', (select id from productos where codigo_barras = '7500000001168'), 111, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Proveedora Dental Puebla'), 34, 'Activo'),
  ('ENT-0000070', '2025-01-12', 'Entrada', (select id from productos where codigo_barras = '7500000001280'), 49, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 107, 'Activo'),
  ('ENT-0000131', '2025-01-13', 'Entrada', (select id from productos where codigo_barras = '7500000001532'), 157, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Dentisum Insumos SA de CV'), 171, 'Activo'),
  ('ENT-0000017', '2025-01-14', 'Entrada', (select id from productos where codigo_barras = '7500000001070'), 20, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dentisum Insumos SA de CV'), 52, 'Activo'),
  ('ENT-0000036', '2025-01-14', 'Entrada', (select id from productos where codigo_barras = '7500000001140'), 33, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 14, 'Activo'),
  ('ENT-0000158', '2025-01-14', 'Entrada', (select id from productos where codigo_barras = '7500000001630'), 24, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Suministros Odontologicos del Centro'), 183, 'Activo'),
  ('ENT-0000078', '2025-01-15', 'Entrada', (select id from productos where codigo_barras = '7500000001308'), 71, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 47, 'Activo'),
  ('ENT-0000089', '2025-01-15', 'Entrada', (select id from productos where codigo_barras = '7500000001343'), 58, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Dentisum Insumos SA de CV'), 174, 'Activo'),
  ('ENT-0000091', '2025-01-15', 'Entrada', (select id from productos where codigo_barras = '7500000001350'), 60, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 57, 'Activo'),
  ('ENT-0000009', '2025-01-16', 'Entrada', (select id from productos where codigo_barras = '7500000001035'), 63, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 137, 'Activo'),
  ('ENT-0000124', '2025-01-16', 'Entrada', (select id from productos where codigo_barras = '7500000001504'), 32, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Suministros Odontologicos del Centro'), 15, 'Activo'),
  ('ENT-0000043', '2025-01-17', 'Entrada', (select id from productos where codigo_barras = '7500000001161'), 139, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 102, 'Activo'),
  ('ENT-0000099', '2025-01-17', 'Entrada', (select id from productos where codigo_barras = '7500000001392'), 181, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 200, 'Activo'),
  ('ENT-0000142', '2025-01-17', 'Entrada', (select id from productos where codigo_barras = '7500000001574'), 33, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Amaredent SA de CV'), 72, 'Activo'),
  ('ENT-0000101', '2025-01-19', 'Entrada', (select id from productos where codigo_barras = '7500000001399'), 136, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 95, 'Activo'),
  ('ENT-0000132', '2025-01-19', 'Entrada', (select id from productos where codigo_barras = '7500000001539'), 45, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Amaredent SA de CV'), 193, 'Activo'),
  ('ENT-0000144', '2025-01-19', 'Entrada', (select id from productos where codigo_barras = '7500000001581'), 45, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Suministros Odontologicos del Centro'), 109, 'Activo'),
  ('ENT-0000168', '2025-01-19', 'Entrada', (select id from productos where codigo_barras = '7500000001672'), 16, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 38, 'Activo'),
  ('ENT-0000085', '2025-01-20', 'Entrada', (select id from productos where codigo_barras = '7500000001329'), 85, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Dentisum Insumos SA de CV'), 67, 'Activo'),
  ('ENT-0000109', '2025-01-20', 'Entrada', (select id from productos where codigo_barras = '7500000001434'), 140, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 169, 'Activo'),
  ('ENT-0000169', '2025-01-20', 'Entrada', (select id from productos where codigo_barras = '7500000001679'), 67, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dentisum Insumos SA de CV'), 37, 'Activo'),
  ('ENT-0000093', '2025-01-23', 'Entrada', (select id from productos where codigo_barras = '7500000001357'), 123, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Amaredent SA de CV'), 95, 'Activo'),
  ('ENT-0000107', '2025-01-23', 'Entrada', (select id from productos where codigo_barras = '7500000001420'), 88, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Suministros Odontologicos del Centro'), 183, 'Activo'),
  ('ENT-0000171', '2025-01-23', 'Entrada', (select id from productos where codigo_barras = '7500000001693'), 33, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 30, 'Activo'),
  ('ENT-0000016', '2025-01-24', 'Entrada', (select id from productos where codigo_barras = '7500000001063'), 128, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Suministros Odontologicos del Centro'), 53, 'Activo'),
  ('ENT-0000018', '2025-01-24', 'Entrada', (select id from productos where codigo_barras = '7500000001077'), 30, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 19, 'Activo'),
  ('ENT-0000060', '2025-01-24', 'Entrada', (select id from productos where codigo_barras = '7500000001238'), 42, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 29, 'Activo'),
  ('ENT-0000063', '2025-01-24', 'Entrada', (select id from productos where codigo_barras = '7500000001252'), 75, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 32, 'Activo'),
  ('ENT-0000105', '2025-01-24', 'Entrada', (select id from productos where codigo_barras = '7500000001413'), 32, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Amaredent SA de CV'), 64, 'Activo'),
  ('ENT-0000001', '2025-01-25', 'Entrada', (select id from productos where codigo_barras = '7500000001000'), 114, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 147, 'Activo'),
  ('ENT-0000052', '2025-01-25', 'Entrada', (select id from productos where codigo_barras = '7500000001196'), 134, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Amaredent SA de CV'), 26, 'Activo'),
  ('ENT-0000150', '2025-01-25', 'Entrada', (select id from productos where codigo_barras = '7500000001602'), 104, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Proveedora Dental Puebla'), 112, 'Activo'),
  ('ENT-0000164', '2025-01-25', 'Entrada', (select id from productos where codigo_barras = '7500000001658'), 70, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 54, 'Activo'),
  ('ENT-0000119', '2025-01-26', 'Entrada', (select id from productos where codigo_barras = '7500000001476'), 31, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Amaredent SA de CV'), 191, 'Activo'),
  ('ENT-0000053', '2025-01-27', 'Entrada', (select id from productos where codigo_barras = '7500000001203'), 65, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Proveedora Dental Puebla'), 77, 'Activo'),
  ('ENT-0000027', '2025-01-28', 'Entrada', (select id from productos where codigo_barras = '7500000001105'), 64, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dentisum Insumos SA de CV'), 32, 'Activo'),
  ('ENT-0000064', '2025-01-28', 'Entrada', (select id from productos where codigo_barras = '7500000001259'), 51, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 14, 'Activo'),
  ('ENT-0000030', '2025-01-30', 'Entrada', (select id from productos where codigo_barras = '7500000001119'), 82, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Dentisum Insumos SA de CV'), 52, 'Activo'),
  ('ENT-0000116', '2025-01-30', 'Entrada', (select id from productos where codigo_barras = '7500000001462'), 40, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 100, 'Activo'),
  ('ENT-0000038', '2025-01-31', 'Entrada', (select id from productos where codigo_barras = '7500000001147'), 28, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Proveedora Dental Puebla'), 42, 'Activo'),
  ('ENT-0000111', '2025-01-31', 'Entrada', (select id from productos where codigo_barras = '7500000001441'), 38, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Dentisum Insumos SA de CV'), 103, 'Activo'),
  ('ENT-0000113', '2025-01-31', 'Entrada', (select id from productos where codigo_barras = '7500000001448'), 87, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 205, 'Activo'),
  ('ENT-0000108', '2025-02-01', 'Entrada', (select id from productos where codigo_barras = '7500000001427'), 98, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Amaredent SA de CV'), 88, 'Activo'),
  ('ENT-0000117', '2025-02-01', 'Entrada', (select id from productos where codigo_barras = '7500000001469'), 84, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 178, 'Activo'),
  ('ENT-0000126', '2025-02-01', 'Entrada', (select id from productos where codigo_barras = '7500000001511'), 125, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Dentisum Insumos SA de CV'), 95, 'Activo'),
  ('ENT-0000160', '2025-02-01', 'Entrada', (select id from productos where codigo_barras = '7500000001644'), 100, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Proveedora Dental Puebla'), 66, 'Activo'),
  ('ENT-0000004', '2025-02-02', 'Entrada', (select id from productos where codigo_barras = '7500000001014'), 35, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 209, 'Activo'),
  ('ENT-0000057', '2025-02-02', 'Entrada', (select id from productos where codigo_barras = '7500000001224'), 141, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 159, 'Activo'),
  ('ENT-0000047', '2025-02-03', 'Entrada', (select id from productos where codigo_barras = '7500000001175'), 147, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 24, 'Activo'),
  ('ENT-0000059', '2025-02-03', 'Entrada', (select id from productos where codigo_barras = '7500000001231'), 83, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 47, 'Activo'),
  ('ENT-0000120', '2025-02-03', 'Entrada', (select id from productos where codigo_barras = '7500000001483'), 56, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Suministros Odontologicos del Centro'), 43, 'Activo'),
  ('ENT-0000003', '2025-02-04', 'Entrada', (select id from productos where codigo_barras = '7500000001007'), 175, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 193, 'Activo'),
  ('ENT-0000015', '2025-02-05', 'Entrada', (select id from productos where codigo_barras = '7500000001056'), 27, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 57, 'Activo'),
  ('ENT-0000103', '2025-02-05', 'Entrada', (select id from productos where codigo_barras = '7500000001406'), 101, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 163, 'Activo'),
  ('ENT-0000068', '2025-02-06', 'Entrada', (select id from productos where codigo_barras = '7500000001273'), 85, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Proveedora Dental Puebla'), 47, 'Activo'),
  ('ENT-0000129', '2025-02-06', 'Entrada', (select id from productos where codigo_barras = '7500000001525'), 86, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Amaredent SA de CV'), 203, 'Activo'),
  ('ENT-0000162', '2025-02-07', 'Entrada', (select id from productos where codigo_barras = '7500000001651'), 71, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 34, 'Activo'),
  ('ENT-0000011', '2025-02-08', 'Entrada', (select id from productos where codigo_barras = '7500000001042'), 156, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 83, 'Activo'),
  ('ENT-0000055', '2025-02-08', 'Entrada', (select id from productos where codigo_barras = '7500000001217'), 43, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 139, 'Activo'),
  ('ENT-0000086', '2025-02-09', 'Entrada', (select id from productos where codigo_barras = '7500000001336'), 71, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 27, 'Activo'),
  ('ENT-0000096', '2025-02-09', 'Entrada', (select id from productos where codigo_barras = '7500000001371'), 33, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dentisum Insumos SA de CV'), 87, 'Activo'),
  ('ENT-0000097', '2025-02-09', 'Entrada', (select id from productos where codigo_barras = '7500000001378'), 121, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Suministros Odontologicos del Centro'), 92, 'Activo'),
  ('ENT-0000166', '2025-02-09', 'Entrada', (select id from productos where codigo_barras = '7500000001665'), 15, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 34, 'Activo'),
  ('ENT-0000013', '2025-02-10', 'Entrada', (select id from productos where codigo_barras = '7500000001049'), 46, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 53, 'Activo'),
  ('ENT-0000065', '2025-02-10', 'Entrada', (select id from productos where codigo_barras = '7500000001266'), 106, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Suministros Odontologicos del Centro'), 79, 'Activo'),
  ('ENT-0000076', '2025-02-10', 'Entrada', (select id from productos where codigo_barras = '7500000001301'), 68, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Proveedora Dental Puebla'), 195, 'Activo'),
  ('ENT-0000098', '2025-02-10', 'Entrada', (select id from productos where codigo_barras = '7500000001385'), 89, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Amaredent SA de CV'), 159, 'Activo'),
  ('ENT-0000121', '2025-02-10', 'Entrada', (select id from productos where codigo_barras = '7500000001490'), 114, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 188, 'Activo'),
  ('ENT-0000075', '2025-02-11', 'Entrada', (select id from productos where codigo_barras = '7500000001294'), 253, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 220, 'Activo'),
  ('ENT-0000147', '2025-02-11', 'Entrada', (select id from productos where codigo_barras = '7500000001595'), 81, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 219, 'Activo'),
  ('ENT-0000029', '2025-02-12', 'Entrada', (select id from productos where codigo_barras = '7500000001112'), 84, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Proveedora Dental Puebla'), 46, 'Activo'),
  ('ENT-0000152', '2025-02-12', 'Entrada', (select id from productos where codigo_barras = '7500000001609'), 42, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Amaredent SA de CV'), 145, 'Activo'),
  ('ENT-0000020', '2025-02-13', 'Entrada', (select id from productos where codigo_barras = '7500000001084'), 39, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 28, 'Activo'),
  ('ENT-0000048', '2025-02-13', 'Entrada', (select id from productos where codigo_barras = '7500000001182'), 84, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 32, 'Activo'),
  ('ENT-0000140', '2025-02-13', 'Entrada', (select id from productos where codigo_barras = '7500000001567'), 176, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 128, 'Activo'),
  ('ENT-0000034', '2025-02-14', 'Entrada', (select id from productos where codigo_barras = '7500000001133'), 63, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 15, 'Activo'),
  ('ENT-0000081', '2025-02-14', 'Entrada', (select id from productos where codigo_barras = '7500000001315'), 34, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 25, 'Activo'),
  ('ENT-0000138', '2025-02-14', 'Entrada', (select id from productos where codigo_barras = '7500000001560'), 204, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 168, 'Activo'),
  ('ENT-0000146', '2025-02-14', 'Entrada', (select id from productos where codigo_barras = '7500000001588'), 171, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Amaredent SA de CV'), 57, 'Activo'),
  ('ENT-0000008', '2025-02-15', 'Entrada', (select id from productos where codigo_barras = '7500000001028'), 87, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 165, 'Activo'),
  ('ENT-0000025', '2025-02-15', 'Entrada', (select id from productos where codigo_barras = '7500000001098'), 38, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Suministros Odontologicos del Centro'), 25, 'Activo'),
  ('ENT-0000159', '2025-02-15', 'Entrada', (select id from productos where codigo_barras = '7500000001637'), 116, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 155, 'Activo'),
  ('ENT-0000007', '2025-02-16', 'Entrada', (select id from productos where codigo_barras = '7500000001021'), 73, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Suministros Odontologicos del Centro'), 76, 'Activo'),
  ('ENT-0000094', '2025-02-17', 'Entrada', (select id from productos where codigo_barras = '7500000001364'), 104, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 135, 'Activo'),
  ('ENT-0000170', '2025-02-17', 'Entrada', (select id from productos where codigo_barras = '7500000001686'), 55, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 55, 'Activo'),
  ('ENT-0000032', '2025-02-18', 'Entrada', (select id from productos where codigo_barras = '7500000001126'), 40, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 18, 'Activo'),
  ('ENT-0000050', '2025-02-18', 'Entrada', (select id from productos where codigo_barras = '7500000001189'), 53, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dentisum Insumos SA de CV'), 162, 'Activo'),
  ('ENT-0000128', '2025-02-18', 'Entrada', (select id from productos where codigo_barras = '7500000001518'), 63, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 57, 'Activo'),
  ('ENT-0000137', '2025-02-18', 'Entrada', (select id from productos where codigo_barras = '7500000001553'), 60, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Suministros Odontologicos del Centro'), 39, 'Activo'),
  ('ENT-0000083', '2025-02-19', 'Entrada', (select id from productos where codigo_barras = '7500000001322'), 172, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Amaredent SA de CV'), 51, 'Activo'),
  ('ENT-0000115', '2025-02-19', 'Entrada', (select id from productos where codigo_barras = '7500000001455'), 89, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Amaredent SA de CV'), 20, 'Activo'),
  ('ENT-0000154', '2025-02-19', 'Entrada', (select id from productos where codigo_barras = '7500000001616'), 94, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 74, 'Activo'),
  ('SAL-0000205', '2025-03-01', 'Salida', (select id from productos where codigo_barras = '7500000001602'), 1, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000148', '2025-03-02', 'Entrada', (select id from productos where codigo_barras = '7500000001595'), 42, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 207, 'Activo'),
  ('SAL-0000230', '2025-03-07', 'Salida', (select id from productos where codigo_barras = '7500000001679'), 4, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000067', '2025-03-08', 'Salida', (select id from productos where codigo_barras = '7500000001161'), 5, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000074', '2025-03-10', 'Entrada', (select id from productos where codigo_barras = '7500000001287'), 15, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Suministros Odontologicos del Centro'), 23, 'Activo'),
  ('SAL-0000207', '2025-03-10', 'Salida', (select id from productos where codigo_barras = '7500000001602'), 3, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000069', '2025-03-13', 'Entrada', (select id from productos where codigo_barras = '7500000001273'), 14, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Proveedora Dental Puebla'), 99, 'Activo'),
  ('SAL-0000043', '2025-03-13', 'Salida', (select id from productos where codigo_barras = '7500000001105'), 4, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000068', '2025-03-14', 'Salida', (select id from productos where codigo_barras = '7500000001161'), 3, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000163', '2025-03-14', 'Salida', (select id from productos where codigo_barras = '7500000001469'), 6, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Cancelado'),
  ('SAL-0000155', '2025-03-20', 'Salida', (select id from productos where codigo_barras = '7500000001448'), 1, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000152', '2025-03-27', 'Salida', (select id from productos where codigo_barras = '7500000001441'), 3, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000232', '2025-03-30', 'Salida', (select id from productos where codigo_barras = '7500000001686'), 9, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000040', '2025-04-01', 'Salida', (select id from productos where codigo_barras = '7500000001098'), 2, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000061', '2025-04-02', 'Entrada', (select id from productos where codigo_barras = '7500000001238'), 27, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Proveedora Dental Puebla'), 39, 'Activo'),
  ('SAL-0000109', '2025-04-02', 'Salida', (select id from productos where codigo_barras = '7500000001308'), 7, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000175', '2025-04-02', 'Salida', (select id from productos where codigo_barras = '7500000001504'), 4, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000002', '2025-04-03', 'Salida', (select id from productos where codigo_barras = '7500000001000'), 6, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000075', '2025-04-05', 'Salida', (select id from productos where codigo_barras = '7500000001189'), 5, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Cancelado'),
  ('ENT-0000087', '2025-04-07', 'Entrada', (select id from productos where codigo_barras = '7500000001336'), 9, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 48, 'Activo'),
  ('SAL-0000052', '2025-04-09', 'Salida', (select id from productos where codigo_barras = '7500000001140'), 1, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000165', '2025-04-10', 'Salida', (select id from productos where codigo_barras = '7500000001469'), 4, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000149', '2025-04-12', 'Entrada', (select id from productos where codigo_barras = '7500000001595'), 19, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Suministros Odontologicos del Centro'), 80, 'Activo'),
  ('SAL-0000180', '2025-04-12', 'Salida', (select id from productos where codigo_barras = '7500000001525'), 3, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000156', '2025-04-15', 'Salida', (select id from productos where codigo_barras = '7500000001448'), 7, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000058', '2025-04-19', 'Salida', (select id from productos where codigo_barras = '7500000001147'), 4, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000234', '2025-04-20', 'Salida', (select id from productos where codigo_barras = '7500000001693'), 3, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000020', '2025-04-24', 'Salida', (select id from productos where codigo_barras = '7500000001056'), 2, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000233', '2025-04-24', 'Salida', (select id from productos where codigo_barras = '7500000001693'), 1, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Cancelado'),
  ('SAL-0000106', '2025-04-25', 'Salida', (select id from productos where codigo_barras = '7500000001301'), 1, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('ENT-0000156', '2025-04-26', 'Entrada', (select id from productos where codigo_barras = '7500000001616'), 19, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dentisum Insumos SA de CV'), 92, 'Activo'),
  ('SAL-0000199', '2025-04-26', 'Salida', (select id from productos where codigo_barras = '7500000001595'), 1, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000108', '2025-04-29', 'Salida', (select id from productos where codigo_barras = '7500000001301'), 5, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000217', '2025-04-29', 'Salida', (select id from productos where codigo_barras = '7500000001644'), 4, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000105', '2025-04-30', 'Salida', (select id from productos where codigo_barras = '7500000001294'), 9, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000079', '2025-05-08', 'Salida', (select id from productos where codigo_barras = '7500000001217'), 1, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000174', '2025-05-12', 'Salida', (select id from productos where codigo_barras = '7500000001497'), 2, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000123', '2025-05-14', 'Entrada', (select id from productos where codigo_barras = '7500000001497'), 10, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Suministros Odontologicos del Centro'), 74, 'Activo'),
  ('SAL-0000054', '2025-05-15', 'Salida', (select id from productos where codigo_barras = '7500000001140'), 3, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000178', '2025-05-20', 'Salida', (select id from productos where codigo_barras = '7500000001518'), 6, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000080', '2025-05-22', 'Entrada', (select id from productos where codigo_barras = '7500000001308'), 13, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 30, 'Activo'),
  ('SAL-0000122', '2025-05-25', 'Salida', (select id from productos where codigo_barras = '7500000001343'), 8, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000027', '2025-05-27', 'Salida', (select id from productos where codigo_barras = '7500000001077'), 4, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000038', '2025-05-30', 'Salida', (select id from productos where codigo_barras = '7500000001091'), 6, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000157', '2025-05-30', 'Salida', (select id from productos where codigo_barras = '7500000001448'), 7, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('ENT-0000006', '2025-05-31', 'Entrada', (select id from productos where codigo_barras = '7500000001014'), 3, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 42, 'Activo'),
  ('SAL-0000012', '2025-05-31', 'Salida', (select id from productos where codigo_barras = '7500000001035'), 5, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000045', '2025-06-01', 'Salida', (select id from productos where codigo_barras = '7500000001112'), 1, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000057', '2025-06-01', 'Salida', (select id from productos where codigo_barras = '7500000001147'), 1, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000033', '2025-06-02', 'Entrada', (select id from productos where codigo_barras = '7500000001126'), 11, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 13, 'Activo'),
  ('SAL-0000211', '2025-06-03', 'Salida', (select id from productos where codigo_barras = '7500000001616'), 6, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000169', '2025-06-04', 'Salida', (select id from productos where codigo_barras = '7500000001490'), 11, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000080', '2025-06-07', 'Salida', (select id from productos where codigo_barras = '7500000001224'), 2, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000210', '2025-06-07', 'Salida', (select id from productos where codigo_barras = '7500000001616'), 10, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000003', '2025-06-08', 'Salida', (select id from productos where codigo_barras = '7500000001000'), 7, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000028', '2025-06-09', 'Salida', (select id from productos where codigo_barras = '7500000001077'), 5, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000104', '2025-06-10', 'Salida', (select id from productos where codigo_barras = '7500000001287'), 1, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000149', '2025-06-13', 'Salida', (select id from productos where codigo_barras = '7500000001434'), 5, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000141', '2025-06-18', 'Salida', (select id from productos where codigo_barras = '7500000001406'), 9, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Cancelado'),
  ('ENT-0000077', '2025-06-19', 'Entrada', (select id from productos where codigo_barras = '7500000001301'), 31, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 148, 'Activo'),
  ('SAL-0000066', '2025-06-19', 'Salida', (select id from productos where codigo_barras = '7500000001161'), 5, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000049', '2025-06-20', 'Entrada', (select id from productos where codigo_barras = '7500000001182'), 21, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Amaredent SA de CV'), 55, 'Activo'),
  ('SAL-0000034', '2025-06-20', 'Salida', (select id from productos where codigo_barras = '7500000001084'), 2, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000077', '2025-06-21', 'Salida', (select id from productos where codigo_barras = '7500000001203'), 4, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000111', '2025-06-22', 'Salida', (select id from productos where codigo_barras = '7500000001308'), 8, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000145', '2025-06-26', 'Salida', (select id from productos where codigo_barras = '7500000001420'), 11, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('ENT-0000143', '2025-07-05', 'Entrada', (select id from productos where codigo_barras = '7500000001574'), 12, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 104, 'Activo'),
  ('SAL-0000010', '2025-07-05', 'Salida', (select id from productos where codigo_barras = '7500000001028'), 11, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000203', '2025-07-06', 'Salida', (select id from productos where codigo_barras = '7500000001595'), 12, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000031', '2025-07-10', 'Entrada', (select id from productos where codigo_barras = '7500000001119'), 43, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 31, 'Activo'),
  ('SAL-0000148', '2025-07-10', 'Salida', (select id from productos where codigo_barras = '7500000001427'), 11, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000167', '2025-07-11', 'Salida', (select id from productos where codigo_barras = '7500000001483'), 4, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000209', '2025-07-13', 'Salida', (select id from productos where codigo_barras = '7500000001616'), 9, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000172', '2025-07-15', 'Entrada', (select id from productos where codigo_barras = '7500000001693'), 10, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 49, 'Activo'),
  ('SAL-0000137', '2025-07-15', 'Salida', (select id from productos where codigo_barras = '7500000001392'), 2, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Cancelado'),
  ('SAL-0000026', '2025-07-17', 'Salida', (select id from productos where codigo_barras = '7500000001077'), 1, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000193', '2025-07-18', 'Salida', (select id from productos where codigo_barras = '7500000001574'), 4, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000071', '2025-07-21', 'Entrada', (select id from productos where codigo_barras = '7500000001280'), 15, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 91, 'Activo'),
  ('SAL-0000078', '2025-07-25', 'Salida', (select id from productos where codigo_barras = '7500000001210'), 3, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000130', '2025-07-26', 'Salida', (select id from productos where codigo_barras = '7500000001378'), 9, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000196', '2025-07-27', 'Salida', (select id from productos where codigo_barras = '7500000001581'), 1, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000055', '2025-07-28', 'Salida', (select id from productos where codigo_barras = '7500000001140'), 3, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000025', '2025-07-30', 'Salida', (select id from productos where codigo_barras = '7500000001070'), 1, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000125', '2025-08-02', 'Entrada', (select id from productos where codigo_barras = '7500000001504'), 10, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 10, 'Activo'),
  ('SAL-0000224', '2025-08-02', 'Salida', (select id from productos where codigo_barras = '7500000001658'), 2, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000165', '2025-08-04', 'Entrada', (select id from productos where codigo_barras = '7500000001658'), 17, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 11, 'Activo'),
  ('SAL-0000009', '2025-08-04', 'Salida', (select id from productos where codigo_barras = '7500000001021'), 3, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000015', '2025-08-06', 'Salida', (select id from productos where codigo_barras = '7500000001042'), 5, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000035', '2025-08-11', 'Entrada', (select id from productos where codigo_barras = '7500000001133'), 24, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 10, 'Activo'),
  ('SAL-0000032', '2025-08-13', 'Salida', (select id from productos where codigo_barras = '7500000001084'), 3, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000098', '2025-08-17', 'Salida', (select id from productos where codigo_barras = '7500000001273'), 2, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000067', '2025-08-20', 'Entrada', (select id from productos where codigo_barras = '7500000001266'), 15, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dentisum Insumos SA de CV'), 148, 'Activo'),
  ('ENT-0000010', '2025-08-21', 'Entrada', (select id from productos where codigo_barras = '7500000001035'), 22, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 108, 'Activo'),
  ('ENT-0000039', '2025-08-24', 'Entrada', (select id from productos where codigo_barras = '7500000001147'), 19, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Suministros Odontologicos del Centro'), 48, 'Activo'),
  ('SAL-0000150', '2025-08-24', 'Salida', (select id from productos where codigo_barras = '7500000001434'), 3, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000074', '2025-08-26', 'Salida', (select id from productos where codigo_barras = '7500000001189'), 5, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000168', '2025-08-28', 'Salida', (select id from productos where codigo_barras = '7500000001483'), 4, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('ENT-0000056', '2025-09-01', 'Entrada', (select id from productos where codigo_barras = '7500000001217'), 9, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Amaredent SA de CV'), 218, 'Activo'),
  ('ENT-0000145', '2025-09-01', 'Entrada', (select id from productos where codigo_barras = '7500000001581'), 6, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dentisum Insumos SA de CV'), 46, 'Activo'),
  ('SAL-0000235', '2025-09-06', 'Salida', (select id from productos where codigo_barras = '7500000001693'), 2, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000126', '2025-09-07', 'Salida', (select id from productos where codigo_barras = '7500000001364'), 12, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000190', '2025-09-07', 'Salida', (select id from productos where codigo_barras = '7500000001553'), 1, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000087', '2025-09-08', 'Salida', (select id from productos where codigo_barras = '7500000001252'), 5, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000102', '2025-09-08', 'Salida', (select id from productos where codigo_barras = '7500000001287'), 2, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000147', '2025-09-09', 'Salida', (select id from productos where codigo_barras = '7500000001427'), 1, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000189', '2025-09-09', 'Salida', (select id from productos where codigo_barras = '7500000001546'), 2, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000221', '2025-09-10', 'Salida', (select id from productos where codigo_barras = '7500000001651'), 4, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000090', '2025-09-11', 'Salida', (select id from productos where codigo_barras = '7500000001266'), 8, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000172', '2025-09-11', 'Salida', (select id from productos where codigo_barras = '7500000001497'), 4, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000133', '2025-09-16', 'Salida', (select id from productos where codigo_barras = '7500000001385'), 9, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000021', '2025-09-17', 'Salida', (select id from productos where codigo_barras = '7500000001056'), 1, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000131', '2025-09-17', 'Salida', (select id from productos where codigo_barras = '7500000001378'), 2, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000176', '2025-09-17', 'Salida', (select id from productos where codigo_barras = '7500000001511'), 11, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000114', '2025-09-19', 'Salida', (select id from productos where codigo_barras = '7500000001322'), 5, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000208', '2025-09-20', 'Salida', (select id from productos where codigo_barras = '7500000001609'), 4, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000092', '2025-09-23', 'Salida', (select id from productos where codigo_barras = '7500000001266'), 8, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000121', '2025-09-23', 'Salida', (select id from productos where codigo_barras = '7500000001336'), 1, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000161', '2025-09-24', 'Entrada', (select id from productos where codigo_barras = '7500000001644'), 59, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 95, 'Activo'),
  ('SAL-0000117', '2025-09-25', 'Salida', (select id from productos where codigo_barras = '7500000001329'), 4, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000061', '2025-10-02', 'Salida', (select id from productos where codigo_barras = '7500000001154'), 1, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000218', '2025-10-05', 'Salida', (select id from productos where codigo_barras = '7500000001644'), 1, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000024', '2025-10-06', 'Salida', (select id from productos where codigo_barras = '7500000001070'), 1, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000154', '2025-10-06', 'Salida', (select id from productos where codigo_barras = '7500000001448'), 12, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000197', '2025-10-06', 'Salida', (select id from productos where codigo_barras = '7500000001588'), 9, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000095', '2025-10-12', 'Salida', (select id from productos where codigo_barras = '7500000001273'), 2, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000050', '2025-10-13', 'Salida', (select id from productos where codigo_barras = '7500000001133'), 1, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000142', '2025-10-13', 'Salida', (select id from productos where codigo_barras = '7500000001406'), 7, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000160', '2025-10-14', 'Salida', (select id from productos where codigo_barras = '7500000001455'), 11, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000100', '2025-10-16', 'Salida', (select id from productos where codigo_barras = '7500000001280'), 7, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000002', '2025-10-17', 'Entrada', (select id from productos where codigo_barras = '7500000001000'), 24, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 148, 'Activo'),
  ('SAL-0000016', '2025-10-18', 'Salida', (select id from productos where codigo_barras = '7500000001049'), 2, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000222', '2025-10-18', 'Salida', (select id from productos where codigo_barras = '7500000001651'), 4, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000066', '2025-10-19', 'Entrada', (select id from productos where codigo_barras = '7500000001266'), 50, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 20, 'Activo'),
  ('ENT-0000090', '2025-10-22', 'Entrada', (select id from productos where codigo_barras = '7500000001343'), 34, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 186, 'Activo'),
  ('SAL-0000037', '2025-10-24', 'Salida', (select id from productos where codigo_barras = '7500000001091'), 1, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000112', '2025-10-28', 'Entrada', (select id from productos where codigo_barras = '7500000001441'), 32, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 56, 'Activo'),
  ('SAL-0000236', '2025-10-30', 'Salida', (select id from productos where codigo_barras = '7500000001693'), 3, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000171', '2025-10-31', 'Salida', (select id from productos where codigo_barras = '7500000001497'), 3, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000082', '2025-11-01', 'Salida', (select id from productos where codigo_barras = '7500000001224'), 5, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000162', '2025-11-01', 'Salida', (select id from productos where codigo_barras = '7500000001469'), 2, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000192', '2025-11-01', 'Salida', (select id from productos where codigo_barras = '7500000001567'), 13, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000118', '2025-11-04', 'Salida', (select id from productos where codigo_barras = '7500000001329'), 7, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000040', '2025-11-05', 'Entrada', (select id from productos where codigo_barras = '7500000001147'), 4, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 32, 'Activo'),
  ('SAL-0000113', '2025-11-05', 'Salida', (select id from productos where codigo_barras = '7500000001322'), 1, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000204', '2025-11-06', 'Salida', (select id from productos where codigo_barras = '7500000001602'), 9, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000114', '2025-11-08', 'Entrada', (select id from productos where codigo_barras = '7500000001448'), 67, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Amaredent SA de CV'), 173, 'Activo'),
  ('SAL-0000198', '2025-11-11', 'Salida', (select id from productos where codigo_barras = '7500000001588'), 8, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000216', '2025-11-11', 'Salida', (select id from productos where codigo_barras = '7500000001644'), 1, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000049', '2025-11-14', 'Salida', (select id from productos where codigo_barras = '7500000001133'), 2, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Cancelado'),
  ('SAL-0000213', '2025-11-15', 'Salida', (select id from productos where codigo_barras = '7500000001630'), 1, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000065', '2025-11-16', 'Salida', (select id from productos where codigo_barras = '7500000001154'), 1, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000231', '2025-11-18', 'Salida', (select id from productos where codigo_barras = '7500000001686'), 6, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000056', '2025-11-20', 'Salida', (select id from productos where codigo_barras = '7500000001147'), 4, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000026', '2025-11-22', 'Entrada', (select id from productos where codigo_barras = '7500000001098'), 8, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 16, 'Activo'),
  ('ENT-0000044', '2025-11-23', 'Entrada', (select id from productos where codigo_barras = '7500000001161'), 33, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 103, 'Activo'),
  ('SAL-0000170', '2025-11-26', 'Salida', (select id from productos where codigo_barras = '7500000001497'), 1, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000151', '2025-11-27', 'Salida', (select id from productos where codigo_barras = '7500000001441'), 1, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000136', '2025-11-29', 'Salida', (select id from productos where codigo_barras = '7500000001392'), 2, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000063', '2025-12-04', 'Salida', (select id from productos where codigo_barras = '7500000001154'), 5, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000200', '2025-12-05', 'Salida', (select id from productos where codigo_barras = '7500000001595'), 10, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000070', '2025-12-08', 'Salida', (select id from productos where codigo_barras = '7500000001175'), 3, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000123', '2025-12-08', 'Salida', (select id from productos where codigo_barras = '7500000001343'), 7, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000153', '2025-12-13', 'Entrada', (select id from productos where codigo_barras = '7500000001609'), 8, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 179, 'Activo'),
  ('ENT-0000151', '2025-12-14', 'Entrada', (select id from productos where codigo_barras = '7500000001602'), 19, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Amaredent SA de CV'), 59, 'Activo'),
  ('SAL-0000164', '2025-12-14', 'Salida', (select id from productos where codigo_barras = '7500000001469'), 1, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000228', '2025-12-14', 'Salida', (select id from productos where codigo_barras = '7500000001672'), 2, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000023', '2025-12-15', 'Entrada', (select id from productos where codigo_barras = '7500000001091'), 27, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Dentisum Insumos SA de CV'), 50, 'Activo'),
  ('SAL-0000004', '2025-12-16', 'Salida', (select id from productos where codigo_barras = '7500000001000'), 5, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000076', '2025-12-16', 'Salida', (select id from productos where codigo_barras = '7500000001196'), 13, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000127', '2025-12-19', 'Entrada', (select id from productos where codigo_barras = '7500000001511'), 15, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 135, 'Activo'),
  ('SAL-0000001', '2025-12-19', 'Salida', (select id from productos where codigo_barras = '7500000001000'), 8, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000183', '2025-12-19', 'Salida', (select id from productos where codigo_barras = '7500000001525'), 1, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000120', '2025-12-20', 'Salida', (select id from productos where codigo_barras = '7500000001336'), 6, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('ENT-0000095', '2025-12-21', 'Entrada', (select id from productos where codigo_barras = '7500000001364'), 19, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Dentisum Insumos SA de CV'), 217, 'Activo'),
  ('ENT-0000082', '2025-12-23', 'Entrada', (select id from productos where codigo_barras = '7500000001315'), 10, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 47, 'Activo'),
  ('SAL-0000188', '2025-12-23', 'Salida', (select id from productos where codigo_barras = '7500000001546'), 1, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000212', '2025-12-24', 'Salida', (select id from productos where codigo_barras = '7500000001623'), 6, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000042', '2025-12-26', 'Entrada', (select id from productos where codigo_barras = '7500000001154'), 8, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 55, 'Activo'),
  ('ENT-0000155', '2025-12-28', 'Entrada', (select id from productos where codigo_barras = '7500000001616'), 33, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Suministros Odontologicos del Centro'), 125, 'Activo'),
  ('ENT-0000058', '2026-01-04', 'Entrada', (select id from productos where codigo_barras = '7500000001224'), 72, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dentisum Insumos SA de CV'), 62, 'Activo'),
  ('SAL-0000069', '2026-01-04', 'Salida', (select id from productos where codigo_barras = '7500000001168'), 1, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('ENT-0000079', '2026-01-06', 'Entrada', (select id from productos where codigo_barras = '7500000001308'), 37, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 25, 'Activo'),
  ('SAL-0000194', '2026-01-08', 'Salida', (select id from productos where codigo_barras = '7500000001574'), 3, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000182', '2026-01-10', 'Salida', (select id from productos where codigo_barras = '7500000001525'), 7, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000106', '2026-01-12', 'Entrada', (select id from productos where codigo_barras = '7500000001413'), 19, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 145, 'Activo'),
  ('SAL-0000008', '2026-01-13', 'Salida', (select id from productos where codigo_barras = '7500000001014'), 4, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000134', '2026-01-14', 'Entrada', (select id from productos where codigo_barras = '7500000001539'), 13, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 124, 'Activo'),
  ('SAL-0000030', '2026-01-17', 'Salida', (select id from productos where codigo_barras = '7500000001084'), 2, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000206', '2026-01-17', 'Salida', (select id from productos where codigo_barras = '7500000001602'), 11, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000226', '2026-01-18', 'Salida', (select id from productos where codigo_barras = '7500000001658'), 5, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000134', '2026-01-19', 'Salida', (select id from productos where codigo_barras = '7500000001392'), 11, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000084', '2026-01-20', 'Entrada', (select id from productos where codigo_barras = '7500000001322'), 19, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Proveedora Dental Puebla'), 115, 'Activo'),
  ('SAL-0000071', '2026-01-20', 'Salida', (select id from productos where codigo_barras = '7500000001175'), 2, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000097', '2026-01-20', 'Salida', (select id from productos where codigo_barras = '7500000001273'), 9, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000125', '2026-01-26', 'Salida', (select id from productos where codigo_barras = '7500000001357'), 11, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000186', '2026-01-26', 'Salida', (select id from productos where codigo_barras = '7500000001539'), 3, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000227', '2026-01-26', 'Salida', (select id from productos where codigo_barras = '7500000001665'), 2, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000099', '2026-01-27', 'Salida', (select id from productos where codigo_barras = '7500000001280'), 3, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000059', '2026-01-28', 'Salida', (select id from productos where codigo_barras = '7500000001147'), 2, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000007', '2026-02-04', 'Salida', (select id from productos where codigo_barras = '7500000001014'), 4, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000139', '2026-02-05', 'Salida', (select id from productos where codigo_barras = '7500000001399'), 3, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000028', '2026-02-08', 'Entrada', (select id from productos where codigo_barras = '7500000001105'), 7, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 10, 'Activo'),
  ('SAL-0000042', '2026-02-10', 'Salida', (select id from productos where codigo_barras = '7500000001105'), 6, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Cancelado'),
  ('SAL-0000215', '2026-02-12', 'Salida', (select id from productos where codigo_barras = '7500000001644'), 7, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000088', '2026-02-13', 'Entrada', (select id from productos where codigo_barras = '7500000001336'), 22, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 55, 'Activo'),
  ('SAL-0000103', '2026-02-13', 'Salida', (select id from productos where codigo_barras = '7500000001287'), 9, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000128', '2026-02-15', 'Salida', (select id from productos where codigo_barras = '7500000001371'), 2, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000039', '2026-02-18', 'Salida', (select id from productos where codigo_barras = '7500000001098'), 3, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000124', '2026-02-19', 'Salida', (select id from productos where codigo_barras = '7500000001350'), 3, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000129', '2026-02-19', 'Salida', (select id from productos where codigo_barras = '7500000001378'), 7, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000029', '2026-02-21', 'Salida', (select id from productos where codigo_barras = '7500000001077'), 1, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000047', '2026-02-23', 'Salida', (select id from productos where codigo_barras = '7500000001119'), 4, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000046', '2026-02-24', 'Salida', (select id from productos where codigo_barras = '7500000001119'), 2, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Cancelado'),
  ('SAL-0000143', '2026-02-24', 'Salida', (select id from productos where codigo_barras = '7500000001406'), 4, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000017', '2026-02-26', 'Salida', (select id from productos where codigo_barras = '7500000001049'), 2, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000181', '2026-02-26', 'Salida', (select id from productos where codigo_barras = '7500000001525'), 7, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000223', '2026-02-26', 'Salida', (select id from productos where codigo_barras = '7500000001651'), 3, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000085', '2026-02-28', 'Salida', (select id from productos where codigo_barras = '7500000001245'), 1, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000035', '2026-03-02', 'Salida', (select id from productos where codigo_barras = '7500000001091'), 4, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000005', '2026-03-03', 'Entrada', (select id from productos where codigo_barras = '7500000001014'), 29, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 212, 'Activo'),
  ('ENT-0000139', '2026-03-04', 'Entrada', (select id from productos where codigo_barras = '7500000001560'), 27, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Amaredent SA de CV'), 20, 'Activo'),
  ('SAL-0000053', '2026-03-05', 'Salida', (select id from productos where codigo_barras = '7500000001140'), 2, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000036', '2026-03-11', 'Salida', (select id from productos where codigo_barras = '7500000001091'), 4, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000044', '2026-03-12', 'Salida', (select id from productos where codigo_barras = '7500000001112'), 3, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000202', '2026-03-15', 'Salida', (select id from productos where codigo_barras = '7500000001595'), 5, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000019', '2026-03-17', 'Entrada', (select id from productos where codigo_barras = '7500000001077'), 27, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dentisum Insumos SA de CV'), 51, 'Activo'),
  ('SAL-0000115', '2026-03-21', 'Salida', (select id from productos where codigo_barras = '7500000001322'), 13, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000051', '2026-03-25', 'Entrada', (select id from productos where codigo_barras = '7500000001189'), 18, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 89, 'Activo'),
  ('SAL-0000091', '2026-03-25', 'Salida', (select id from productos where codigo_barras = '7500000001266'), 9, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000051', '2026-03-26', 'Salida', (select id from productos where codigo_barras = '7500000001133'), 2, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000021', '2026-03-27', 'Entrada', (select id from productos where codigo_barras = '7500000001084'), 13, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 56, 'Activo'),
  ('ENT-0000110', '2026-03-28', 'Entrada', (select id from productos where codigo_barras = '7500000001434'), 33, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Amaredent SA de CV'), 114, 'Activo'),
  ('ENT-0000136', '2026-03-29', 'Entrada', (select id from productos where codigo_barras = '7500000001546'), 8, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 15, 'Activo'),
  ('SAL-0000159', '2026-03-29', 'Salida', (select id from productos where codigo_barras = '7500000001455'), 15, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000104', '2026-04-01', 'Entrada', (select id from productos where codigo_barras = '7500000001406'), 17, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 70, 'Activo'),
  ('SAL-0000083', '2026-04-01', 'Salida', (select id from productos where codigo_barras = '7500000001231'), 2, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000110', '2026-04-03', 'Salida', (select id from productos where codigo_barras = '7500000001308'), 7, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000127', '2026-04-03', 'Salida', (select id from productos where codigo_barras = '7500000001364'), 10, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000088', '2026-04-04', 'Salida', (select id from productos where codigo_barras = '7500000001252'), 1, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000225', '2026-04-05', 'Salida', (select id from productos where codigo_barras = '7500000001658'), 3, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000140', '2026-04-07', 'Salida', (select id from productos where codigo_barras = '7500000001399'), 1, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000187', '2026-04-12', 'Salida', (select id from productos where codigo_barras = '7500000001539'), 5, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000141', '2026-04-14', 'Entrada', (select id from productos where codigo_barras = '7500000001567'), 81, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 79, 'Activo'),
  ('SAL-0000014', '2026-04-14', 'Salida', (select id from productos where codigo_barras = '7500000001035'), 1, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000086', '2026-04-14', 'Salida', (select id from productos where codigo_barras = '7500000001252'), 6, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000195', '2026-04-14', 'Salida', (select id from productos where codigo_barras = '7500000001574'), 4, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('ENT-0000102', '2026-04-16', 'Entrada', (select id from productos where codigo_barras = '7500000001399'), 40, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dentisum Insumos SA de CV'), 164, 'Activo'),
  ('SAL-0000072', '2026-04-18', 'Salida', (select id from productos where codigo_barras = '7500000001182'), 3, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000041', '2026-04-19', 'Salida', (select id from productos where codigo_barras = '7500000001105'), 6, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000094', '2026-04-20', 'Salida', (select id from productos where codigo_barras = '7500000001273'), 9, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000184', '2026-04-24', 'Salida', (select id from productos where codigo_barras = '7500000001532'), 10, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000167', '2026-04-25', 'Entrada', (select id from productos where codigo_barras = '7500000001665'), 3, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 59, 'Activo'),
  ('SAL-0000019', '2026-04-26', 'Salida', (select id from productos where codigo_barras = '7500000001049'), 3, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000116', '2026-04-27', 'Salida', (select id from productos where codigo_barras = '7500000001329'), 4, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000100', '2026-04-28', 'Entrada', (select id from productos where codigo_barras = '7500000001392'), 81, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Proveedora Dental Puebla'), 31, 'Activo'),
  ('SAL-0000081', '2026-05-02', 'Salida', (select id from productos where codigo_barras = '7500000001224'), 10, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000191', '2026-05-04', 'Salida', (select id from productos where codigo_barras = '7500000001560'), 15, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000033', '2026-05-05', 'Salida', (select id from productos where codigo_barras = '7500000001084'), 2, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000135', '2026-05-05', 'Salida', (select id from productos where codigo_barras = '7500000001392'), 2, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000037', '2026-05-11', 'Entrada', (select id from productos where codigo_barras = '7500000001140'), 5, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Grupo Dental Higiene y Salud'), 44, 'Activo'),
  ('SAL-0000093', '2026-05-12', 'Salida', (select id from productos where codigo_barras = '7500000001266'), 7, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000018', '2026-05-13', 'Salida', (select id from productos where codigo_barras = '7500000001049'), 1, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000014', '2026-05-16', 'Entrada', (select id from productos where codigo_barras = '7500000001049'), 12, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Comercializadora Dental Azteca'), 12, 'Activo'),
  ('SAL-0000048', '2026-05-16', 'Salida', (select id from productos where codigo_barras = '7500000001126'), 1, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000144', '2026-05-18', 'Salida', (select id from productos where codigo_barras = '7500000001413'), 2, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000179', '2026-05-20', 'Salida', (select id from productos where codigo_barras = '7500000001525'), 9, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000112', '2026-05-21', 'Salida', (select id from productos where codigo_barras = '7500000001315'), 4, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000132', '2026-05-21', 'Salida', (select id from productos where codigo_barras = '7500000001385'), 12, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000130', '2026-05-24', 'Entrada', (select id from productos where codigo_barras = '7500000001525'), 43, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Suministros Odontologicos del Centro'), 188, 'Activo'),
  ('SAL-0000084', '2026-05-27', 'Salida', (select id from productos where codigo_barras = '7500000001238'), 1, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000161', '2026-05-27', 'Salida', (select id from productos where codigo_barras = '7500000001462'), 2, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000133', '2026-05-31', 'Entrada', (select id from productos where codigo_barras = '7500000001539'), 27, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Suministros Odontologicos del Centro'), 55, 'Activo'),
  ('SAL-0000005', '2026-06-01', 'Salida', (select id from productos where codigo_barras = '7500000001007'), 9, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000089', '2026-06-01', 'Salida', (select id from productos where codigo_barras = '7500000001259'), 4, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000073', '2026-06-04', 'Salida', (select id from productos where codigo_barras = '7500000001182'), 11, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000062', '2026-06-05', 'Salida', (select id from productos where codigo_barras = '7500000001154'), 5, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000201', '2026-06-06', 'Salida', (select id from productos where codigo_barras = '7500000001595'), 2, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000107', '2026-06-09', 'Salida', (select id from productos where codigo_barras = '7500000001301'), 4, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000220', '2026-06-10', 'Salida', (select id from productos where codigo_barras = '7500000001651'), 4, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000158', '2026-06-11', 'Salida', (select id from productos where codigo_barras = '7500000001455'), 8, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000118', '2026-06-12', 'Entrada', (select id from productos where codigo_barras = '7500000001469'), 32, (select id from usuarios where nombre = 'Lalo'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 60, 'Activo'),
  ('ENT-0000073', '2026-06-13', 'Entrada', (select id from productos where codigo_barras = '7500000001287'), 42, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dentisum Insumos SA de CV'), 96, 'Activo'),
  ('SAL-0000006', '2026-06-13', 'Salida', (select id from productos where codigo_barras = '7500000001014'), 2, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000166', '2026-06-14', 'Salida', (select id from productos where codigo_barras = '7500000001476'), 1, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000023', '2026-06-17', 'Salida', (select id from productos where codigo_barras = '7500000001063'), 8, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000219', '2026-06-17', 'Salida', (select id from productos where codigo_barras = '7500000001651'), 6, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000096', '2026-06-21', 'Salida', (select id from productos where codigo_barras = '7500000001273'), 6, (select id from usuarios where nombre = 'Gaston'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000101', '2026-06-21', 'Salida', (select id from productos where codigo_barras = '7500000001287'), 4, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('ENT-0000024', '2026-06-22', 'Entrada', (select id from productos where codigo_barras = '7500000001091'), 9, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Suministros Odontologicos del Centro'), 49, 'Activo'),
  ('SAL-0000138', '2026-06-22', 'Salida', (select id from productos where codigo_barras = '7500000001399'), 3, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000185', '2026-06-24', 'Salida', (select id from productos where codigo_barras = '7500000001539'), 2, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000022', '2026-06-27', 'Salida', (select id from productos where codigo_barras = '7500000001063'), 3, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000146', '2026-06-27', 'Salida', (select id from productos where codigo_barras = '7500000001420'), 7, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000011', '2026-07-03', 'Salida', (select id from productos where codigo_barras = '7500000001028'), 4, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000177', '2026-07-03', 'Salida', (select id from productos where codigo_barras = '7500000001511'), 8, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000045', '2026-07-04', 'Entrada', (select id from productos where codigo_barras = '7500000001161'), 28, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 90, 'Activo'),
  ('ENT-0000012', '2026-07-07', 'Entrada', (select id from productos where codigo_barras = '7500000001042'), 39, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Distribuidora Dental del Sur'), 197, 'Activo'),
  ('SAL-0000060', '2026-07-08', 'Salida', (select id from productos where codigo_barras = '7500000001147'), 1, (select id from usuarios where nombre = 'Miriam Castillo'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000173', '2026-07-08', 'Salida', (select id from productos where codigo_barras = '7500000001497'), 1, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000013', '2026-07-09', 'Salida', (select id from productos where codigo_barras = '7500000001035'), 2, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000214', '2026-07-10', 'Salida', (select id from productos where codigo_barras = '7500000001637'), 7, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000119', '2026-07-11', 'Salida', (select id from productos where codigo_barras = '7500000001336'), 6, (select id from usuarios where nombre = 'Pedro Gomez'), 'Recepcion', NULL, 0, 'Activo'),
  ('SAL-0000153', '2026-07-11', 'Salida', (select id from productos where codigo_barras = '7500000001441'), 1, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000229', '2026-07-13', 'Salida', (select id from productos where codigo_barras = '7500000001679'), 4, (select id from usuarios where nombre = 'Jorge Herrera'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000064', '2026-07-14', 'Salida', (select id from productos where codigo_barras = '7500000001154'), 4, (select id from usuarios where nombre = 'Ana Torres'), 'Clinica', NULL, 0, 'Activo'),
  ('SAL-0000031', '2026-07-15', 'Salida', (select id from productos where codigo_barras = '7500000001084'), 1, (select id from usuarios where nombre = 'Sofia Martinez'), 'Clinica', NULL, 0, 'Activo'),
  ('ENT-0000092', '2026-07-19', 'Entrada', (select id from productos where codigo_barras = '7500000001350'), 21, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Dental Import de Mexico SA de CV'), 183, 'Activo'),
  ('ENT-0000163', '2026-07-19', 'Entrada', (select id from productos where codigo_barras = '7500000001651'), 12, (select id from usuarios where nombre = 'Carlos Ramirez'), 'Almacen', (select id from proveedores where razon_social = 'Proveedora Dental Puebla'), 46, 'Activo');
