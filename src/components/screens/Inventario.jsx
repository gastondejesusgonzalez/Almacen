import { useEffect, useState } from 'react';
import { inventario } from '../../lib/api';
import { mapInventario } from '../../lib/mappers';
import { colors, table, tableWrap, th, thRight, td, tdRight, tdMono, tr, badgeStyle } from '../../styles/tokens';
import { statusColors, exportCSV } from '../../utils/format';

export default function Inventario() {
  const [searchInv, setSearchInv] = useState('');
  const [rows, setRows] = useState([]);

  useEffect(() => {
    let cancelled = false;
    const t = setTimeout(() => {
      inventario
        .list(searchInv)
        .then((data) => {
          if (!cancelled) setRows(data.map(mapInventario));
        })
        .catch(() => {});
    }, 200);
    return () => {
      cancelled = true;
      clearTimeout(t);
    };
  }, [searchInv]);

  const onExport = () => {
    exportCSV(
      'inventario.csv',
      ['code', 'desc', 'ubicacion', 'min', 'max', 'existencia', 'estado'],
      rows.map((r) => ({ code: r.code, desc: r.desc, ubicacion: r.ubicacion, min: r.min, max: r.max, existencia: r.existencia, estado: r.estado }))
    );
  };

  return (
    <div>
      <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: 20, flexWrap: 'wrap', gap: 12 }}>
        <div>
          <div style={{ fontSize: 22, fontWeight: 700 }}>Inventario</div>
          <div style={{ fontSize: 14, color: colors.textMuted, marginTop: 2 }}>Se calcula automáticamente: entradas − salidas</div>
        </div>
        <div style={{ display: 'flex', gap: 10 }}>
          <input
            value={searchInv}
            onChange={(e) => setSearchInv(e.target.value)}
            placeholder="Buscar por código o descripción"
            style={{ padding: '11px 14px', borderRadius: 10, border: `1px solid ${colors.borderInput}`, fontSize: 13.5, minWidth: 260, boxSizing: 'border-box', outline: 'none' }}
          />
          <button onClick={onExport} style={{ padding: '11px 16px', borderRadius: 10, border: `1px solid ${colors.borderButton}`, background: 'white', fontSize: 13, fontWeight: 600, cursor: 'pointer', color: colors.textMuted2, whiteSpace: 'nowrap' }}>
            Exportar CSV
          </button>
        </div>
      </div>
      <div style={tableWrap}>
        <table style={table}>
          <thead>
            <tr style={{ background: colors.tableHeadBg }}>
              <th style={th}>Código</th>
              <th style={th}>Descripción</th>
              <th style={th}>Ubicación</th>
              <th style={thRight}>Mín / Máx</th>
              <th style={thRight}>Existencia</th>
              <th style={th}>Estado</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => {
              const st = statusColors(r.estado);
              return (
                <tr key={r.id} style={tr}>
                  <td style={tdMono}>{r.code}</td>
                  <td style={{ ...td, fontWeight: 600 }}>{r.desc}</td>
                  <td style={{ ...td, color: colors.textMuted }}>{r.ubicacion}</td>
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
