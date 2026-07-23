import { supabase } from './supabaseClient';

const TOKEN_KEY = 'almacen_token';

export function getToken() {
  return localStorage.getItem(TOKEN_KEY) || '';
}

function setToken(token) {
  if (token) localStorage.setItem(TOKEN_KEY, token);
  else localStorage.removeItem(TOKEN_KEY);
}

async function call(fn, args = {}) {
  const { data, error } = await supabase.rpc(fn, args);
  if (error) throw new Error(error.message || 'Error de conexion con el servidor');
  return data;
}

async function callWithToken(fn, args = {}) {
  return call(fn, { p_token: getToken(), ...args });
}

export async function login(loginId, password) {
  const data = await call('rpc_login', { p_login: loginId, p_password: password });
  setToken(data.token);
  return data.user;
}

export async function logout() {
  try {
    await callWithToken('rpc_logout');
  } finally {
    setToken(null);
  }
}

export async function sessionCheck() {
  if (!getToken()) return null;
  const user = await callWithToken('rpc_session_check');
  if (!user) setToken(null);
  return user;
}

// Productos
export const productos = {
  list: (search = '') => callWithToken('rpc_productos_list', { p_search: search }),
  create: (p) =>
    callWithToken('rpc_producto_create', {
      p_desc: p.desc,
      p_categoria_id: p.categoriaId,
      p_unidad_id: p.unidadId,
      p_ubicacion: p.ubicacion,
      p_stock_min: p.min,
      p_stock_max: p.max,
      p_codigo_barras: p.codigo || null,
    }),
  update: (id, p) =>
    callWithToken('rpc_producto_update', {
      p_id: id,
      p_desc: p.desc,
      p_categoria_id: p.categoriaId,
      p_unidad_id: p.unidadId,
      p_ubicacion: p.ubicacion,
      p_stock_min: p.min,
      p_stock_max: p.max,
    }),
  toggle: (id) => callWithToken('rpc_producto_toggle', { p_id: id }),
};

// Proveedores
export const proveedores = {
  list: (search = '') => callWithToken('rpc_proveedores_list', { p_search: search }),
  create: (p) =>
    callWithToken('rpc_proveedor_create', {
      p_razon_social: p.razonSocial,
      p_representante: p.representante,
      p_telefono: p.telefono,
      p_email: p.email,
    }),
  update: (id, p) =>
    callWithToken('rpc_proveedor_update', {
      p_id: id,
      p_razon_social: p.razonSocial,
      p_representante: p.representante,
      p_telefono: p.telefono,
      p_email: p.email,
    }),
  toggle: (id) => callWithToken('rpc_proveedor_toggle', { p_id: id }),
};

// Categorias / unidades
export const categorias = {
  list: () => callWithToken('rpc_categorias_list'),
  create: (nombre) => callWithToken('rpc_categoria_create', { p_nombre: nombre }),
  remove: (id) => callWithToken('rpc_categoria_delete', { p_id: id }),
};

export const unidades = {
  list: () => callWithToken('rpc_unidades_list'),
  create: (nombre) => callWithToken('rpc_unidad_create', { p_nombre: nombre }),
  remove: (id) => callWithToken('rpc_unidad_delete', { p_id: id }),
};

// Usuarios (solo Administrador)
export const usuarios = {
  list: (search = '') => callWithToken('rpc_usuarios_list', { p_search: search }),
  create: (u) =>
    callWithToken('rpc_usuario_create', {
      p_login: u.login,
      p_nombre: u.nombre,
      p_rol: u.rol,
      p_area: u.area,
      p_password: u.password || '12345',
    }),
  update: (id, u) =>
    callWithToken('rpc_usuario_update', {
      p_id: id,
      p_nombre: u.nombre,
      p_rol: u.rol,
      p_area: u.area,
      p_password: u.password || null,
    }),
  toggle: (id) => callWithToken('rpc_usuario_toggle', { p_id: id }),
};

// Inventario
export const inventario = {
  list: (search = '') => callWithToken('rpc_inventario_list', { p_search: search }),
};

// Movimientos
export const movimientos = {
  list: ({ desde, hasta, search } = {}) =>
    callWithToken('rpc_movimientos_list', { p_desde: desde || null, p_hasta: hasta || null, p_search: search || '' }),
  registrar: ({ tipo, proveedorId, items }) =>
    callWithToken('rpc_movimiento_registrar', {
      p_tipo: tipo,
      p_items: items,
      p_proveedor_id: proveedorId || null,
    }),
  cancelar: (id) => callWithToken('rpc_movimiento_cancelar', { p_id: id }),
  reactivar: (id) => callWithToken('rpc_movimiento_reactivar', { p_id: id }),
};

export const reportes = {
  get: (desde, hasta) => callWithToken('rpc_reportes', { p_desde: desde || null, p_hasta: hasta || null }),
};

export const catalogoLog = {
  list: () => callWithToken('rpc_catalogo_log_list'),
};

export const clinica = {
  get: () => callWithToken('rpc_clinica_get'),
  update: (c) =>
    callWithToken('rpc_clinica_update', {
      p_nombre: c.nombre,
      p_direccion: c.direccion,
      p_telefono: c.telefono,
      p_logo_url: c.logoUrl || null,
    }),
};
