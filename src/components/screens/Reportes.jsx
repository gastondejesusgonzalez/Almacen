import { useEffect, useState } from 'react';
import { reportes, movimientos } from '../../lib/api';
import { mapMovimiento } from '../../lib/mappers';
import { colors, table, tableWrap, th, thRight, td, tdRight, tdMono, tr, smallBadgeStyle } from '../../styles/tokens';
import { money } from '../../utils/format';

const emptyReport = {
  kpi_salidas: 0,
  kpi_entradas: 0,
  kpi_costo_entradas: 0,
  kpi_cancelados: 0,
  kpi_valor_inventario: 0,
  salidas_por_usuario: [],
  salidas_por_area: [],
  entradas_por_proveedor: [],
  top_productos: [],
};

export default function Reportes() {
  const [reportFrom, setReportFrom] = useState('');
  const [reportTo, setReportTo] = useState('');
  const [report, setReport] = useState(emptyReport);
  const [searchMov, setSearchMov] = useState('');
  const [bitacoraRows, setBitacoraRows] = useState([]);

  useEffect(() => {
    reportes
      .get(reportFrom || null, reportTo || null)
      .then((r) => setReport(r))
      .catch(() => setReport(emptyReport));
  }, [reportFrom, reportTo]);

  useEffect(() => {
    let cancelled = false;
    const t = setTimeout(() => {
      movimientos
        .list({ desde: reportFrom || null, hasta: reportTo || null, search: searchMov })
        .then((rows) => {
          if (!cancelled) setBitacoraRows(rows.map(mapMovimiento));
        })
        .catch(() => {});
    }, 200);
    return () => {
      cancelled = true;
      clearTimeout(t);
    };
  }, [reportFrom, reportTo, searchMov]);

  const kpiSalidas = report.kpi_salidas || 0;
  const kpiEntradas = report.kpi_entradas || 0;
  const maxBar = Math.max(kpiEntradas, kpiSalidas, 1);
  const barEntradasWidth = (kpiEntradas / maxBar) * 100;
  const barSalidasWidth = (kpiSalidas / maxBar) * 100;

  const entradasPorProveedor = (report.entradas_por_proveedor || []).map((row) => ({ label: row.label, value: money(row.value) }));

  return (
    <div>
      <div style={{ marginBottom: 20 }}>
        <div style={{ fontSize: 22, fontWeight: 700 }}>Reportes</div>
        <div style={{ fontSize: 14, color: colors.textMuted, marginTop: 2 }}>Métricas del periodo seleccionado</div>
      </div>

      <div style={{ display: 'flex', gap: 12, alignItems: 'end', marginBottom: 20, flexWrap: 'wrap' }}>
        <div>
          <label style={{ fontSize: 12, fontWeight: 600, color: colors.textMuted2 }}>Desde</label>
          <input
            type="date"
            value={reportFrom}
            onChange={(e) => setReportFrom(e.target.value)}
            style={{ display: 'block', marginTop: 6, padding: '10px 12px', borderRadius: 10, border: `1px solid ${colors.borderInput}`, fontSize: 13.5 }}
          />
        </div>
        <div>
          <label style={{ fontSize: 12, fontWeight: 600, color: colors.textMuted2 }}>Hasta</label>
          <input
            type="date"
            value={reportTo}
            onChange={(e) => setReportTo(e.target.value)}
            style={{ display: 'block', marginTop: 6, padding: '10px 12px', borderRadius: 10, border: `1px solid ${colors.borderInput}`, fontSize: 13.5 }}
          />
        </div>
        <button
          onClick={() => {
            setReportFrom('');
            setReportTo('');
          }}
          style={{ padding: '10px 16px', borderRadius: 10, border: `1px solid ${colors.borderButton}`, background: 'white', fontSize: 13, fontWeight: 600, cursor: 'pointer', color: colors.textMuted2 }}
        >
          Ver todas las fechas
        </button>
      </div>

      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(5,1fr)', gap: 14, marginBottom: 20 }}>
        <div style={{ background: 'white', border: `1px solid ${colors.border}`, borderRadius: 12, padding: '16px 18px' }}>
          <div style={{ fontSize: 11.5, fontWeight: 700, color: colors.textMuted, textTransform: 'uppercase' }}>Salidas (unid.)</div>
          <div style={{ fontSize: 24, fontWeight: 800, marginTop: 6 }}>{kpiSalidas}</div>
        </div>
        <div style={{ background: 'white', border: `1px solid ${colors.border}`, borderRadius: 12, padding: '16px 18px' }}>
          <div style={{ fontSize: 11.5, fontWeight: 700, color: colors.textMuted, textTransform: 'uppercase' }}>Entradas (unid.)</div>
          <div style={{ fontSize: 24, fontWeight: 800, marginTop: 6 }}>{kpiEntradas}</div>
        </div>
        <div style={{ background: 'white', border: `1px solid ${colors.border}`, borderRadius: 12, padding: '16px 18px' }}>
          <div style={{ fontSize: 11.5, fontWeight: 700, color: colors.textMuted, textTransform: 'uppercase' }}>Costo entradas</div>
          <div style={{ fontSize: 24, fontWeight: 800, marginTop: 6 }}>{money(report.kpi_costo_entradas)}</div>
        </div>
        <div style={{ background: 'white', border: `1px solid ${colors.border}`, borderRadius: 12, padding: '16px 18px' }}>
          <div style={{ fontSize: 11.5, fontWeight: 700, color: colors.textMuted, textTransform: 'uppercase' }}>Valor inventario</div>
          <div style={{ fontSize: 24, fontWeight: 800, marginTop: 6 }}>{money(report.kpi_valor_inventario)}</div>
        </div>
        <div style={{ background: 'white', border: `1px solid ${colors.border}`, borderRadius: 12, padding: '16px 18px' }}>
          <div style={{ fontSize: 11.5, fontWeight: 700, color: colors.textMuted, textTransform: 'uppercase' }}>Cancelados</div>
          <div style={{ fontSize: 24, fontWeight: 800, marginTop: 6 }}>{report.kpi_cancelados}</div>
        </div>
      </div>

      <div style={{ background: 'white', border: `1px solid ${colors.border}`, borderRadius: 14, padding: 20, marginBottom: 20 }}>
        <div style={{ fontSize: 14, fontWeight: 700, marginBottom: 14 }}>Entradas vs. salidas del periodo (unidades)</div>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
            <span style={{ width: 70, fontSize: 12.5, color: colors.textMuted }}>Entradas</span>
            <div style={{ flex: 1, background: colors.tableHeadBg, borderRadius: 6, overflow: 'hidden', height: 20 }}>
              <div style={{ height: '100%', width: `${barEntradasWidth}%`, background: 'oklch(0.5 0.14 250)' }} />
            </div>
            <span style={{ width: 50, textAlign: 'right', fontSize: 13, fontWeight: 700 }}>{kpiEntradas}</span>
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
            <span style={{ width: 70, fontSize: 12.5, color: colors.textMuted }}>Salidas</span>
            <div style={{ flex: 1, background: colors.tableHeadBg, borderRadius: 6, overflow: 'hidden', height: 20 }}>
              <div style={{ height: '100%', width: `${barSalidasWidth}%`, background: 'oklch(0.55 0.12 175)' }} />
            </div>
            <span style={{ width: 50, textAlign: 'right', fontSize: 13, fontWeight: 700 }}>{kpiSalidas}</span>
          </div>
        </div>
      </div>

      <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 20, marginBottom: 20 }}>
        <div style={{ background: 'white', border: `1px solid ${colors.border}`, borderRadius: 14, padding: 20 }}>
          <div style={{ fontSize: 14, fontWeight: 700, marginBottom: 12 }}>Salidas por usuario (autodespacho)</div>
          {(report.salidas_por_usuario || []).map((row, i) => (
            <div key={i} style={{ display: 'flex', justifyContent: 'space-between', padding: '8px 0', borderBottom: `1px solid ${colors.borderLighter}`, fontSize: 13.5 }}>
              <span>{row.label}</span>
              <span style={{ fontWeight: 700 }}>{row.value}</span>
            </div>
          ))}
        </div>
        <div style={{ background: 'white', border: `1px solid ${colors.border}`, borderRadius: 14, padding: 20 }}>
          <div style={{ fontSize: 14, fontWeight: 700, marginBottom: 12 }}>Salidas por área</div>
          {(report.salidas_por_area || []).map((row, i) => (
            <div key={i} style={{ display: 'flex', justifyContent: 'space-between', padding: '8px 0', borderBottom: `1px solid ${colors.borderLighter}`, fontSize: 13.5 }}>
              <span>{row.label}</span>
              <span style={{ fontWeight: 700 }}>{row.value}</span>
            </div>
          ))}
        </div>
      </div>

      <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 20, marginBottom: 24 }}>
        <div style={{ background: 'white', border: `1px solid ${colors.border}`, borderRadius: 14, padding: 20 }}>
          <div style={{ fontSize: 14, fontWeight: 700, marginBottom: 12 }}>Entradas por proveedor ($)</div>
          {entradasPorProveedor.map((row, i) => (
            <div key={i} style={{ display: 'flex', justifyContent: 'space-between', padding: '8px 0', borderBottom: `1px solid ${colors.borderLighter}`, fontSize: 13.5 }}>
              <span>{row.label}</span>
              <span style={{ fontWeight: 700 }}>{row.value}</span>
            </div>
          ))}
        </div>
        <div style={{ background: 'white', border: `1px solid ${colors.border}`, borderRadius: 14, padding: 20 }}>
          <div style={{ fontSize: 14, fontWeight: 700, marginBottom: 12 }}>Productos más consumidos (top 5)</div>
          {(report.top_productos || []).map((row, i) => (
            <div key={i} style={{ display: 'flex', justifyContent: 'space-between', padding: '8px 0', borderBottom: `1px solid ${colors.borderLighter}`, fontSize: 13.5 }}>
              <span>{row.label}</span>
              <span style={{ fontWeight: 700 }}>{row.value}</span>
            </div>
          ))}
        </div>
      </div>

      <div>
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: 12, flexWrap: 'wrap', gap: 10 }}>
          <div style={{ fontSize: 16, fontWeight: 700 }}>Bitácora de movimientos — quién sacó o ingresó qué</div>
          <input
            value={searchMov}
            onChange={(e) => setSearchMov(e.target.value)}
            placeholder="Buscar por producto, usuario o código"
            style={{ padding: '10px 14px', borderRadius: 10, border: `1px solid ${colors.borderInput}`, fontSize: 13, minWidth: 260, boxSizing: 'border-box', outline: 'none' }}
          />
        </div>
        <div style={tableWrap}>
          <table style={{ ...table, fontSize: 13 }}>
            <thead>
              <tr style={{ background: colors.tableHeadBg }}>
                <th style={{ ...th, padding: '10px 14px', fontSize: 11 }}>Folio</th>
                <th style={{ ...th, padding: '10px 14px', fontSize: 11 }}>Fecha</th>
                <th style={{ ...th, padding: '10px 14px', fontSize: 11 }}>Tipo</th>
                <th style={{ ...th, padding: '10px 14px', fontSize: 11 }}>Producto</th>
                <th style={{ ...thRight, padding: '10px 14px', fontSize: 11 }}>Cantidad</th>
                <th style={{ ...th, padding: '10px 14px', fontSize: 11 }}>Usuario</th>
                <th style={{ ...th, padding: '10px 14px', fontSize: 11 }}>Área</th>
                <th style={{ ...th, padding: '10px 14px', fontSize: 11 }}>Estado</th>
              </tr>
            </thead>
            <tbody>
              {bitacoraRows.map((m) => {
                const tipoColors =
                  m.tipo === 'Entrada' ? { bg: 'oklch(0.94 0.03 250)', fg: 'oklch(0.4 0.14 250)' } : { bg: 'oklch(0.94 0.05 175)', fg: 'oklch(0.42 0.11 175)' };
                const estadoColors =
                  m.estado === 'Activo' ? { bg: 'oklch(0.94 0.05 150)', fg: 'oklch(0.48 0.13 150)' } : { bg: 'oklch(0.94 0.05 25)', fg: 'oklch(0.5 0.19 25)' };
                return (
                  <tr key={m.id} style={tr}>
                    <td style={{ ...tdMono, padding: '10px 14px' }}>{m.folio}</td>
                    <td style={{ ...td, padding: '10px 14px', color: colors.textMuted }}>{m.fecha}</td>
                    <td style={{ ...td, padding: '10px 14px' }}>
                      <span style={smallBadgeStyle(tipoColors.bg, tipoColors.fg)}>{m.tipo}</span>
                    </td>
                    <td style={{ ...td, padding: '10px 14px', fontWeight: 600 }}>{m.desc}</td>
                    <td style={{ ...tdRight, padding: '10px 14px', fontWeight: 700 }}>{m.qty}</td>
                    <td style={{ ...td, padding: '10px 14px' }}>{m.usuario}</td>
                    <td style={{ ...td, padding: '10px 14px', color: colors.textMuted }}>{m.area}</td>
                    <td style={{ ...td, padding: '10px 14px' }}>
                      <span style={smallBadgeStyle(estadoColors.bg, estadoColors.fg)}>{m.estado}</span>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
}
