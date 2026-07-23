import { useEffect, useState } from 'react';
import { useAlmacen } from '../context/AlmacenContext';
import { clinica as clinicaApi } from '../lib/api';
import { colors, ROLE_COLORS, badgeStyle } from '../styles/tokens';
import NavIcon from './common/NavIcon';
import Toast from './common/Toast';

import Menu from './screens/Menu';
import Salida from './screens/Salida';
import Entrada from './screens/Entrada';
import Inventario from './screens/Inventario';
import Alertas from './screens/Alertas';
import Reportes from './screens/Reportes';
import MovCancel from './screens/MovCancel';
import Gestion from './screens/Gestion';
import Catalogos from './screens/Catalogos';

const NAV_BY_ROLE = {
  Operador: [{ key: 'salida', title: 'Registrar salida', subtitle: 'Autodespacho: escanea tu producto', icon: 'salida', color: 'oklch(0.55 0.12 175)' }],
  Almacenista: [
    { key: 'entrada', title: 'Registrar entrada', subtitle: 'Captura de compras y proveedores', icon: 'entrada', color: 'oklch(0.5 0.14 250)' },
    { key: 'salida', title: 'Registrar salida', subtitle: 'Autodespacho de producto', icon: 'salida', color: 'oklch(0.55 0.12 175)' },
    { key: 'inventario', title: 'Inventario', subtitle: 'Existencias actuales por producto', icon: 'inventario', color: 'oklch(0.4 0.02 255)' },
    { key: 'alertas', title: 'Alertas de stock', subtitle: 'Productos por pedir o excedidos', icon: 'alertas', color: 'oklch(0.55 0.16 40)' },
    { key: 'reportes', title: 'Reportes', subtitle: 'Métricas de entradas y salidas', icon: 'reportes', color: 'oklch(0.48 0.14 300)' },
    { key: 'catalogos', title: 'Catálogos', subtitle: 'Productos y proveedores', icon: 'catalogos', color: 'oklch(0.45 0.03 255)' },
    { key: 'movCancel', title: 'Corrección de movimientos', subtitle: 'Cancela un movimiento capturado por error', icon: 'movCancel', color: 'oklch(0.55 0.19 25)' },
  ],
  Administrador: [
    { key: 'entrada', title: 'Registrar entrada', subtitle: 'Captura de compras y proveedores', icon: 'entrada', color: 'oklch(0.5 0.14 250)' },
    { key: 'salida', title: 'Registrar salida', subtitle: 'Autodespacho de producto', icon: 'salida', color: 'oklch(0.55 0.12 175)' },
    { key: 'inventario', title: 'Inventario', subtitle: 'Existencias actuales por producto', icon: 'inventario', color: 'oklch(0.4 0.02 255)' },
    { key: 'alertas', title: 'Alertas de stock', subtitle: 'Productos por pedir o excedidos', icon: 'alertas', color: 'oklch(0.55 0.16 40)' },
    { key: 'reportes', title: 'Reportes', subtitle: 'Métricas de entradas y salidas', icon: 'reportes', color: 'oklch(0.48 0.14 300)' },
    { key: 'catalogos', title: 'Catálogos', subtitle: 'Productos, usuarios y proveedores', icon: 'catalogos', color: 'oklch(0.45 0.03 255)' },
    { key: 'movCancel', title: 'Corrección de movimientos', subtitle: 'Cancela un movimiento capturado por error', icon: 'movCancel', color: 'oklch(0.55 0.19 25)' },
    { key: 'gestion', title: 'Gestión del sistema', subtitle: 'Nombre, dirección y logo de la clínica', icon: 'gestion', color: 'oklch(0.46 0.14 50)' },
  ],
};

export default function AppShell() {
  const { currentUser, screen, setScreen, goMenu, logout, toastMsg } = useAlmacen();
  const [clinicName, setClinicName] = useState('Clínica Dental Sonrisas');

  useEffect(() => {
    let cancelled = false;
    clinicaApi
      .get()
      .then((c) => {
        if (!cancelled && c && c.nombre) setClinicName(c.nombre);
      })
      .catch(() => {});
    return () => {
      cancelled = true;
    };
  }, []);

  const navCards = NAV_BY_ROLE[currentUser.rol] || [];
  const roleColor = ROLE_COLORS[currentUser.rol];
  const isMenuActive = screen === 'menu';

  return (
    <div style={{ minHeight: '100vh', background: colors.pageBg, fontFamily: "-apple-system,'Segoe UI',Helvetica,Arial,sans-serif", color: colors.textPrimary }}>
      <div style={{ display: 'flex', minHeight: '100vh' }}>
        <aside
          style={{
            width: 252,
            flexShrink: 0,
            background: 'white',
            borderRight: `1px solid ${colors.border}`,
            display: 'flex',
            flexDirection: 'column',
            position: 'sticky',
            top: 0,
            height: '100vh',
          }}
        >
          <div style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '20px 18px', borderBottom: `1px solid ${colors.borderLighter}` }}>
            <div
              style={{
                width: 36,
                height: 36,
                borderRadius: 9,
                background: colors.navIconIdleBg,
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                fontSize: 10,
                fontWeight: 700,
                color: colors.textMuted,
                flexShrink: 0,
              }}
            >
              Logo
            </div>
            <div style={{ fontSize: 14.5, fontWeight: 700, lineHeight: 1.25 }}>{clinicName}</div>
          </div>

          <div style={{ flex: 1, overflowY: 'auto', padding: '14px 12px', display: 'flex', flexDirection: 'column', gap: 3 }}>
            <div
              onClick={goMenu}
              style={{
                display: 'flex',
                alignItems: 'center',
                gap: 11,
                padding: '10px 14px',
                borderRadius: 10,
                cursor: 'pointer',
                background: isMenuActive ? colors.navActiveBg : 'transparent',
              }}
            >
              <div
                style={{
                  width: 28,
                  height: 28,
                  borderRadius: 8,
                  background: isMenuActive ? colors.accent : colors.navIconIdleBg,
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'center',
                  flexShrink: 0,
                }}
              >
                <NavIcon type="inicio" color={isMenuActive ? 'white' : colors.navIconIdleColor} size="sm" />
              </div>
              <span style={{ fontSize: 13.5, fontWeight: isMenuActive ? 700 : 600, color: isMenuActive ? colors.navActiveText : colors.navInactiveText }}>Inicio</span>
            </div>

            {navCards.map((c) => {
              const active = screen === c.key;
              return (
                <div
                  key={c.key}
                  onClick={() => setScreen(c.key)}
                  style={{
                    display: 'flex',
                    alignItems: 'center',
                    gap: 11,
                    padding: '10px 14px',
                    borderRadius: 10,
                    cursor: 'pointer',
                    background: active ? colors.navActiveBg : 'transparent',
                  }}
                >
                  <div
                    style={{
                      width: 28,
                      height: 28,
                      borderRadius: 8,
                      background: active ? c.color : colors.navIconIdleBg,
                      display: 'flex',
                      alignItems: 'center',
                      justifyContent: 'center',
                      flexShrink: 0,
                    }}
                  >
                    <NavIcon type={c.icon} color={active ? 'white' : colors.navIconIdleColor} size="sm" />
                  </div>
                  <span style={{ fontSize: 13.5, fontWeight: active ? 700 : 600, color: active ? colors.navActiveText : colors.navInactiveText }}>{c.title}</span>
                </div>
              );
            })}
          </div>

          <div style={{ padding: '16px 18px', borderTop: `1px solid ${colors.borderLighter}` }}>
            <div style={{ display: 'flex', flexDirection: 'column', gap: 2, marginBottom: 10 }}>
              <span style={{ fontSize: 13.5, fontWeight: 700 }}>{currentUser.nombre}</span>
              <span style={badgeStyle(roleColor.bg, roleColor.fg)}>{currentUser.rol}</span>
            </div>
            <button
              onClick={logout}
              style={{
                width: '100%',
                padding: 9,
                borderRadius: 8,
                border: `1px solid ${colors.borderButton}`,
                background: 'white',
                fontSize: 12.5,
                fontWeight: 600,
                cursor: 'pointer',
                color: colors.textMuted2,
              }}
            >
              Cerrar sesión
            </button>
          </div>
        </aside>

        <div style={{ flex: 1, minWidth: 0, padding: '36px 40px 60px', boxSizing: 'border-box' }}>
          <div style={{ maxWidth: 1180, margin: '0 auto' }}>
            {screen === 'menu' && <Menu navCards={navCards} />}
            {screen === 'salida' && <Salida />}
            {screen === 'entrada' && <Entrada />}
            {screen === 'inventario' && <Inventario />}
            {screen === 'alertas' && <Alertas />}
            {screen === 'reportes' && <Reportes />}
            {screen === 'catalogos' && <Catalogos />}
            {screen === 'movCancel' && <MovCancel />}
            {screen === 'gestion' && <Gestion clinicName={clinicName} setClinicName={setClinicName} />}
          </div>
        </div>
      </div>

      <Toast message={toastMsg} />
    </div>
  );
}
