import { useEffect, useState } from 'react';
import { useAlmacen } from '../../context/AlmacenContext';
import { movimientos } from '../../lib/api';
import { mapMovimiento } from '../../lib/mappers';
import { colors, table, tableWrap, th, thRight, td, tdRight, tdMono, tr, smallBadgeStyle } from '../../styles/tokens';

export default function MovCancel() {
  const { showToast } = useAlmacen();
  const [movSearch, setMovSearch] = useState('');
  const [rows, setRows] = useState([]);

  useEffect(() => {
    const q = movSearch.trim();
    if (!q) {
      setRows([]);
      return;
    }
    let cancelled = false;
    const t = setTimeout(() => {
      movimientos
        .list({ search: q })
        .then((data) => {
          if (!cancelled) setRows(data.map(mapMovimiento).slice(0, 60));
        })
        .catch(() => {});
    }, 200);
    return () => {
      cancelled = true;
      clearTimeout(t);
    };
  }, [movSearch]);

  const doToggle = async (m) => {
    try {
      if (m.estado === 'Activo') {
        await movimientos.cancelar(m.id);
        showToast(`Movimiento cancelado: ${m.folio}`);
      } else {
        await movimientos.reactivar(m.id);
        showToast(`Movimiento reactivado: ${m.folio}`);
      }
      setRows(rows.map((r) => (r.id === m.id ? { ...r, estado: m.estado === 'Activo' ? 'Cancelado' : 'Activo' } : r)));
    } catch (e) {
      showToast('Error: ' + e.message);
    }
  };

  const hasQuery = !!movSearch.trim();

  return (
    <div>
      <div style={{ marginBottom: 20 }}>
        <div style={{ fontSize: 22, fontWeight: 700 }}>Corrección de movimientos</div>
        <div style={{ fontSize: 14, color: colors.textMuted, marginTop: 2 }}>
          Busca un movimiento capturado por error y márcalo como Cancelado. Nunca se elimina el registro.
        </div>
      </div>
      <input
        value={movSearch}
        onChange={(e) => setMovSearch(e.target.value)}
        placeholder="Buscar por folio, código, producto o usuario"
        style={{ padding: '12px 16px', borderRadius: 10, border: `1px solid ${colors.borderInput}`, fontSize: 14, minWidth: 340, boxSizing: 'border-box', outline: 'none', marginBottom: 18 }}
      />
      {!hasQuery ? (
        <div style={{ fontSize: 13.5, color: colors.textMuted3 }}>Escribe para buscar un movimiento.</div>
      ) : (
        <div style={tableWrap}>
          <table style={table}>
            <thead>
              <tr style={{ background: colors.tableHeadBg }}>
                <th style={th}>Folio</th>
                <th style={th}>Fecha</th>
                <th style={th}>Tipo</th>
                <th style={th}>Producto</th>
                <th style={thRight}>Cantidad</th>
                <th style={th}>Usuario</th>
                <th style={th}>Estado</th>
                <th style={thRight}>Acción</th>
              </tr>
            </thead>
            <tbody>
              {rows.map((m) => {
                const estadoColors =
                  m.estado === 'Activo' ? { bg: 'oklch(0.94 0.05 150)', fg: 'oklch(0.48 0.13 150)' } : { bg: 'oklch(0.94 0.05 25)', fg: 'oklch(0.5 0.19 25)' };
                return (
                  <tr key={m.id} style={tr}>
                    <td style={tdMono}>{m.folio}</td>
                    <td style={{ ...td, color: colors.textMuted }}>{m.fecha}</td>
                    <td style={td}>{m.tipo}</td>
                    <td style={{ ...td, fontWeight: 600 }}>{m.desc}</td>
                    <td style={{ ...tdRight, fontWeight: 700 }}>{m.qty}</td>
                    <td style={td}>{m.usuario}</td>
                    <td style={td}>
                      <span style={smallBadgeStyle(estadoColors.bg, estadoColors.fg)}>{m.estado}</span>
                    </td>
                    <td style={tdRight}>
                      <button onClick={() => doToggle(m)} style={{ border: 'none', background: 'none', color: colors.accent, fontSize: 12.5, fontWeight: 700, cursor: 'pointer' }}>
                        {m.estado === 'Activo' ? 'Cancelar' : 'Reactivar'}
                      </button>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
          {rows.length === 0 ? <div style={{ padding: 24, textAlign: 'center', fontSize: 13.5, color: colors.textMuted3 }}>Sin resultados</div> : null}
        </div>
      )}
    </div>
  );
}
