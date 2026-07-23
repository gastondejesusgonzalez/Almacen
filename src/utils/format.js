// Helpers portados verbatim (adaptados a funciones planas, sin `this`) desde
// dc_script.js: money(), statusFor() y exportCSV().

export function money(n) {
  return '$' + Number(n || 0).toLocaleString('es-MX', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
}

// Misma logica de umbrales que dc_script.js#statusFor. El backend (rpc_inventario_list)
// ya calcula esto mismo del lado del servidor (ver v_inventario en schema.sql), pero se
// deja disponible por si se necesita recalcular en el cliente.
export function statusFor(existencia, min, max) {
  if (existencia <= min) return { label: 'PEDIR', bg: 'oklch(0.94 0.05 25)', fg: 'oklch(0.5 0.19 25)' };
  if (existencia <= min * 1.3) return { label: 'BAJO', bg: 'oklch(0.94 0.06 80)', fg: 'oklch(0.5 0.14 80)' };
  if (existencia > max) return { label: 'EXCEDIDO', bg: 'oklch(0.94 0.04 300)', fg: 'oklch(0.48 0.13 300)' };
  return { label: 'OK', bg: 'oklch(0.94 0.05 150)', fg: 'oklch(0.48 0.13 150)' };
}

const STATUS_COLORS = {
  PEDIR: { bg: 'oklch(0.94 0.05 25)', fg: 'oklch(0.5 0.19 25)' },
  BAJO: { bg: 'oklch(0.94 0.06 80)', fg: 'oklch(0.5 0.14 80)' },
  EXCEDIDO: { bg: 'oklch(0.94 0.04 300)', fg: 'oklch(0.48 0.13 300)' },
  OK: { bg: 'oklch(0.94 0.05 150)', fg: 'oklch(0.48 0.13 150)' },
};

// El backend ya manda la etiqueta de estado calculada (OK/BAJO/PEDIR/EXCEDIDO);
// esto solo mapea esa etiqueta a los mismos colores que statusFor().
export function statusColors(label) {
  return STATUS_COLORS[label] || STATUS_COLORS.OK;
}

export function estadoBadgeColors(activo) {
  return activo
    ? { bg: 'oklch(0.94 0.05 150)', fg: 'oklch(0.48 0.13 150)' }
    : { bg: 'oklch(0.94 0.05 25)', fg: 'oklch(0.5 0.19 25)' };
}

export function exportCSV(filename, headers, rows) {
  const esc = (v) => `"${String(v == null ? '' : v).replace(/"/g, '""')}"`;
  const lines = [headers.map(esc).join(',')].concat(rows.map((r) => headers.map((h) => esc(r[h])).join(',')));
  const blob = new Blob(['﻿' + lines.join('\r\n')], { type: 'text/csv;charset=utf-8;' });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  document.body.removeChild(a);
  URL.revokeObjectURL(url);
}
