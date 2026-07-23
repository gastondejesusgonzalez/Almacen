import { useEffect, useState } from 'react';
import { useAlmacen } from '../../context/AlmacenContext';
import { inventario, movimientos, reportes } from '../../lib/api';
import { mapInventario, mapMovimiento } from '../../lib/mappers';
import { colors, statCard } from '../../styles/tokens';
import { money } from '../../utils/format';
import NavIcon from '../common/NavIcon';

export default function Menu({ navCards }) {
  const { currentUser, setScreen } = useAlmacen();
  const isOperador = currentUser.rol === 'Operador';

  const [movimientosHoyCount, setMovimientosHoyCount] = useState(0);
  const [countPedir, setCountPedir] = useState(0);
  const [countBajo, setCountBajo] = useState(0);
  const [kpiValorInventario, setKpiValorInventario] = useState(money(0));

  const [misSalidasHoy, setMisSalidasHoy] = useState(0);
  const [misSalidasMes, setMisSalidasMes] = useState(0);
  const [misUnidadesTotal, setMisUnidadesTotal] = useState(0);
  const [ultimoMov, setUltimoMov] = useState(null);

  useEffect(() => {
    let cancelled = false;
    const todayISO = new Date().toISOString().slice(0, 10);

    if (isOperador) {
      movimientos
        .list({})
        .then((rows) => {
          if (cancelled) return;
          const mine = rows
            .map(mapMovimiento)
            .filter((m) => m.usuario === currentUser.nombre && m.estado === 'Activo')
            .sort((a, b) => a.fecha.localeCompare(b.fecha));
          const monthPrefix = todayISO.slice(0, 7);
          setMisSalidasHoy(mine.filter((m) => m.fecha === todayISO).length);
          setMisSalidasMes(mine.filter((m) => m.fecha.startsWith(monthPrefix)).length);
          setMisUnidadesTotal(mine.reduce((a, m) => a + m.qty, 0));
          setUltimoMov(mine[mine.length - 1] || null);
        })
        .catch(() => {});
    } else {
      inventario
        .list('')
        .then((rows) => {
          if (cancelled) return;
          const mapped = rows.map(mapInventario);
          setCountPedir(mapped.filter((r) => r.estado === 'PEDIR').length);
          setCountBajo(mapped.filter((r) => r.estado === 'BAJO').length);
        })
        .catch(() => {});
      movimientos
        .list({})
        .then((rows) => {
          if (cancelled) return;
          const mapped = rows.map(mapMovimiento);
          setMovimientosHoyCount(mapped.filter((m) => m.fecha === todayISO && m.estado === 'Activo').length);
        })
        .catch(() => {});
      reportes
        .get()
        .then((r) => {
          if (cancelled) return;
          setKpiValorInventario(money(r.kpi_valor_inventario));
        })
        .catch(() => {});
    }

    return () => {
      cancelled = true;
    };
  }, [isOperador, currentUser.nombre]);

  return (
    <div>
      <div style={{ marginBottom: 26 }}>
        <div style={{ fontSize: 23, fontWeight: 700 }}>Hola, {currentUser.nombre.split(' ')[0]}</div>
        <div style={{ fontSize: 14, color: colors.textMuted, marginTop: 2 }}>Esto es lo que pasa hoy en el almacén</div>
      </div>

      {!isOperador && (
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(4,1fr)', gap: 14, marginBottom: 30 }}>
          <div style={statCard}>
            <div style={{ fontSize: 11.5, fontWeight: 700, color: colors.textMuted, textTransform: 'uppercase', letterSpacing: '0.04em' }}>Movimientos hoy</div>
            <div style={{ fontSize: 26, fontWeight: 800, marginTop: 6 }}>{movimientosHoyCount}</div>
          </div>
          <div style={statCard}>
            <div style={{ fontSize: 11.5, fontWeight: 700, color: colors.textMuted, textTransform: 'uppercase', letterSpacing: '0.04em' }}>Por pedir</div>
            <div style={{ fontSize: 26, fontWeight: 800, marginTop: 6, color: 'oklch(0.5 0.19 25)' }}>{countPedir}</div>
          </div>
          <div style={statCard}>
            <div style={{ fontSize: 11.5, fontWeight: 700, color: colors.textMuted, textTransform: 'uppercase', letterSpacing: '0.04em' }}>Stock bajo</div>
            <div style={{ fontSize: 26, fontWeight: 800, marginTop: 6, color: 'oklch(0.55 0.13 80)' }}>{countBajo}</div>
          </div>
          <div style={statCard}>
            <div style={{ fontSize: 11.5, fontWeight: 700, color: colors.textMuted, textTransform: 'uppercase', letterSpacing: '0.04em' }}>Valor de inventario</div>
            <div style={{ fontSize: 26, fontWeight: 800, marginTop: 6 }}>{kpiValorInventario}</div>
          </div>
        </div>
      )}

      {isOperador && (
        <>
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3,1fr)', gap: 14, marginBottom: 30 }}>
            <div style={statCard}>
              <div style={{ fontSize: 11.5, fontWeight: 700, color: colors.textMuted, textTransform: 'uppercase', letterSpacing: '0.04em' }}>Tus salidas hoy</div>
              <div style={{ fontSize: 26, fontWeight: 800, marginTop: 6 }}>{misSalidasHoy}</div>
            </div>
            <div style={statCard}>
              <div style={{ fontSize: 11.5, fontWeight: 700, color: colors.textMuted, textTransform: 'uppercase', letterSpacing: '0.04em' }}>Tus salidas este mes</div>
              <div style={{ fontSize: 26, fontWeight: 800, marginTop: 6 }}>{misSalidasMes}</div>
            </div>
            <div style={statCard}>
              <div style={{ fontSize: 11.5, fontWeight: 700, color: colors.textMuted, textTransform: 'uppercase', letterSpacing: '0.04em' }}>Unidades retiradas (total)</div>
              <div style={{ fontSize: 26, fontWeight: 800, marginTop: 6 }}>{misUnidadesTotal}</div>
            </div>
          </div>
          {ultimoMov && (
            <div style={{ ...statCard, marginBottom: 30 }}>
              <div style={{ fontSize: 11.5, fontWeight: 700, color: colors.textMuted, textTransform: 'uppercase', letterSpacing: '0.04em', marginBottom: 8 }}>Tu última salida</div>
              <div style={{ fontSize: 14.5, fontWeight: 600 }}>{ultimoMov.desc}</div>
              <div style={{ fontSize: 12.5, color: colors.textMuted, marginTop: 2 }}>
                {ultimoMov.folio} · {ultimoMov.fecha}
              </div>
            </div>
          )}
        </>
      )}

      <div style={{ fontSize: 14.5, fontWeight: 700, marginBottom: 14 }}>Accesos rápidos</div>
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill,minmax(220px,1fr))', gap: 16 }}>
        {navCards.map((c) => (
          <div
            key={c.key}
            onClick={() => setScreen(c.key)}
            style={{
              background: 'white',
              border: `1px solid ${colors.border}`,
              borderRadius: 14,
              padding: 20,
              cursor: 'pointer',
              transition: 'transform .15s,box-shadow .15s',
            }}
          >
            <div
              style={{
                width: 42,
                height: 42,
                borderRadius: 10,
                background: c.color,
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
              }}
            >
              <NavIcon type={c.icon} size="lg" />
            </div>
            <div style={{ fontSize: 15.5, fontWeight: 700, marginTop: 14 }}>{c.title}</div>
            <div style={{ fontSize: 12.5, color: colors.textMuted, marginTop: 4, lineHeight: 1.4 }}>{c.subtitle}</div>
          </div>
        ))}
      </div>
    </div>
  );
}
