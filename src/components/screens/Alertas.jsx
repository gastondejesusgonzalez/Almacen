import { useEffect, useState } from 'react';
import { inventario } from '../../lib/api';
import { mapInventario } from '../../lib/mappers';
import { colors, table, tableWrap, th, thRight, td, tdRight, tdMono, tr, badgeStyle } from '../../styles/tokens';
import { statusColors } from '../../utils/format';

const ORDER = { PEDIR: 0, BAJO: 1, EXCEDIDO: 2 };

export default function Alertas() {
  const [rows, setRows] = useState([]);

  useEffect(() => {
    inventario
      .list('')
      .then((data) => setRows(data.map(mapInventario)))
      .catch(() => {});
  }, []);

  const countPedir = rows.filter((r) => r.estado === 'PEDIR').length;
  const countBajo = rows.filter((r) => r.estado === 'BAJO').length;
  const countExcedido = rows.filter((r) => r.estado === 'EXCEDIDO').length;
  const alertRows = rows.filter((r) => r.estado !== 'OK').sort((a, b) => ORDER[a.estado] - ORDER[b.estado]);

  return (
    <div>
      <div style={{ marginBottom: 20 }}>
        <div style={{ fontSize: 22, fontWeight: 700 }}>Alertas de stock</div>
        <div style={{ fontSize: 14, color: colors.textMuted, marginTop: 2 }}>Productos que requieren atención</div>
      </div>
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3,1fr)', gap: 14, marginBottom: 20 }}>
        <div style={{ background: 'white', border: `1px solid ${colors.border}`, borderLeft: '4px solid oklch(0.55 0.19 25)', borderRadius: 12, padding: '16px 18px' }}>
          <div style={{ fontSize: 12, fontWeight: 700, color: 'oklch(0.55 0.19 25)', textTransform: 'uppercase', letterSpacing: '0.04em' }}>Pedir ya</div>
          <div style={{ fontSize: 26, fontWeight: 800, marginTop: 4 }}>{countPedir}</div>
        </div>
        <div style={{ background: 'white', border: `1px solid ${colors.border}`, borderLeft: '4px solid oklch(0.68 0.15 80)', borderRadius: 12, padding: '16px 18px' }}>
          <div style={{ fontSize: 12, fontWeight: 700, color: 'oklch(0.55 0.13 80)', textTransform: 'uppercase', letterSpacing: '0.04em' }}>Stock bajo</div>
          <div style={{ fontSize: 26, fontWeight: 800, marginTop: 4 }}>{countBajo}</div>
        </div>
        <div style={{ background: 'white', border: `1px solid ${colors.border}`, borderLeft: '4px solid oklch(0.5 0.13 300)', borderRadius: 12, padding: '16px 18px' }}>
          <div style={{ fontSize: 12, fontWeight: 700, color: 'oklch(0.5 0.13 300)', textTransform: 'uppercase', letterSpacing: '0.04em' }}>Excedido</div>
          <div style={{ fontSize: 26, fontWeight: 800, marginTop: 4 }}>{countExcedido}</div>
        </div>
      </div>
      <div style={tableWrap}>
        <table style={table}>
          <thead>
            <tr style={{ background: colors.tableHeadBg }}>
              <th style={th}>Código</th>
              <th style={th}>Descripción</th>
              <th style={thRight}>Mín / Máx</th>
              <th style={thRight}>Existencia</th>
              <th style={th}>Estado</th>
            </tr>
          </thead>
          <tbody>
            {alertRows.map((r) => {
              const st = statusColors(r.estado);
              return (
                <tr key={r.id} style={tr}>
                  <td style={tdMono}>{r.code}</td>
                  <td style={{ ...td, fontWeight: 600 }}>{r.desc}</td>
                  <td style={{ ...tdRight, color: colors.textMuted }}>
                    {r.min} / {r.max}
                  </td>
                  <td style={{ ...tdRight, fontWeight: 700 }}>{r.existencia}</td>
                  <td style={td}>
                    <span style={badgeStyle(st.bg, st.fg)}>{r.estado}</span>
                  </td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>
    </div>
  );
}
