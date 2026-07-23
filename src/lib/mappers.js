// Convierte las filas que devuelven las funciones rpc_* (columnas en snake_case,
// pegadas al esquema de la base) a la forma corta que usa toda la UI
// (code, desc, min, max, qty, usuario, costo, etc.), la misma que usaba el
// prototipo original.

export function mapProducto(p) {
  return {
    id: p.id,
    code: p.codigo_barras,
    desc: p.descripcion,
    categoriaId: p.categoria_id,
    unidadId: p.unidad_id,
    categoria: p.categoria,
    unidad: p.unidad,
    ubicacion: p.ubicacion,
    min: p.stock_min,
    max: p.stock_max,
    activo: p.activo,
  };
}

export function mapProveedor(p) {
  return {
    id: p.id,
    code: p.codigo,
    razonSocial: p.razon_social,
    representante: p.representante,
    telefono: p.telefono,
    email: p.email,
    activo: p.activo,
  };
}

export function mapUsuario(u) {
  return {
    id: u.id,
    login: u.login,
    nombre: u.nombre,
    rol: u.rol,
    area: u.area,
    activo: u.activo,
  };
}

export function mapMovimiento(m) {
  return {
    id: m.id,
    folio: m.folio,
    fecha: m.fecha,
    tipo: m.tipo,
    code: m.codigo_barras,
    desc: m.descripcion,
    qty: m.cantidad,
    usuario: m.usuario_nombre,
    area: m.area,
    proveedor: m.proveedor,
    costo: Number(m.costo_unitario),
    estado: m.estado,
  };
}

export function mapInventario(v) {
  return {
    id: v.id,
    code: v.codigo_barras,
    desc: v.descripcion,
    ubicacion: v.ubicacion,
    min: v.stock_min,
    max: v.stock_max,
    existencia: Number(v.existencia),
    estado: v.estado,
  };
}
