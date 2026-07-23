import { useEffect, useState } from 'react';
import { catalogoLog } from '../../../lib/api';
import { colors, table, tableWrap, th, td, tr } from '../../../styles/tokens';

export default function CatalogoLog() {
  const [rows, setRows] = useState([]);

  useEffect(() => {
    catalogoLog
      .list()
      .then((data) =>
        setRows(
          data.map((l) => {
            const dt = new Date(l.fecha);
            return {
              id: l.id,
              fecha: isNaN(dt) ? '' : dt.toISOString().slice(0, 10),
              hora: isNaN(dt) ? '' : dt.toTimeString().slice(0, 5),
              tipo: l.catalogo,
              accion: l.accion,
              detalle: l.detalle,
              usuario: l.usuario_nombre,
            };
          })
        )
      )
      .catch(() => {});
  }, []);

  return (
    <div style={tableWrap}>
      <table style={table}>
        <thead>
          <tr style={{ background: colors.tableHeadBg }}>
            <th style={th}>Fecha</th>
            <th style={th}>Hora</th>
            <th style={th}>Catálogo</th>
            <th style={th}>Acción</th>
            <th style={th}>Detalle</th>
            <th style={th}>Usuario</th>
          </tr>
        </thead>
        <tbody>
          {rows.map((l) => (
            <tr key={l.id} style={tr}>
              <td style={{ ...td, padding: '10px 16px', color: colors.textMuted }}>{l.fecha}</td>
              <td style={{ ...td, padding: '10px 16px', color: colors.textMuted }}>{l.hora}</td>
              <td style={{ ...td, padding: '10px 16px', fontWeight: 600 }}>{l.tipo}</td>
              <td style={{ ...td, padding: '10px 16px' }}>{l.accion}</td>
              <td style={{ ...td, padding: '10px 16px', color: colors.textMuted }}>{l.detalle}</td>
              <td style={{ ...td, padding: '10px 16px', color: colors.textMuted }}>{l.usuario}</td>
            </tr>
          ))}
        </tbody>
      </table>
      {rows.length === 0 ? <div style={{ padding: 24, textAlign: 'center', fontSize: 13.5, color: colors.textMuted3 }}>Aún no hay cambios registrados en los catálogos</div> : null}
    </div>
  );
}
