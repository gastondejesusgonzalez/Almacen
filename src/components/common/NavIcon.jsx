// Iconos dibujados a mano con divs/CSS (sin libreria de iconos), tal como el
// original en sistema_almacen.dc.html. `size` controla si se usa la version
// chica del sidebar (14px) o la grande de las tarjetas de "Accesos rapidos"
// (16-17px, siempre blanca).

export default function NavIcon({ type, color, size = 'sm' }) {
  const c = color;
  if (size === 'sm') {
    switch (type) {
      case 'inicio':
        return (
          <div style={{ position: 'relative', width: 14, height: 13 }}>
            <div style={{ position: 'absolute', top: 0, left: 0, width: 0, height: 0, borderLeft: '7px solid transparent', borderRight: '7px solid transparent', borderBottom: `6px solid ${c}` }} />
            <div style={{ position: 'absolute', top: 5, left: 2, width: 10, height: 7, background: c, borderRadius: '0 0 1px 1px' }} />
          </div>
        );
      case 'entrada':
        return (
          <div style={{ position: 'relative', width: 14, height: 14 }}>
            <div style={{ position: 'absolute', top: 0, left: 6, width: 2, height: 6, background: c, borderRadius: 1 }} />
            <div style={{ position: 'absolute', top: 5, left: 3, width: 0, height: 0, borderLeft: '4px solid transparent', borderRight: '4px solid transparent', borderTop: `5px solid ${c}` }} />
            <div style={{ position: 'absolute', bottom: 0, left: 0, width: 14, height: 2, background: c, borderRadius: 1 }} />
          </div>
        );
      case 'salida':
        return (
          <div style={{ position: 'relative', width: 14, height: 14 }}>
            <div style={{ position: 'absolute', bottom: 2, left: 6, width: 2, height: 6, background: c, borderRadius: 1 }} />
            <div style={{ position: 'absolute', top: 0, left: 3, width: 0, height: 0, borderLeft: '4px solid transparent', borderRight: '4px solid transparent', borderBottom: `5px solid ${c}` }} />
            <div style={{ position: 'absolute', bottom: 0, left: 0, width: 14, height: 2, background: c, borderRadius: 1 }} />
          </div>
        );
      case 'inventario':
        return (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 3, width: 14 }}>
            <div style={{ height: 2.5, width: '100%', background: c, borderRadius: 1 }} />
            <div style={{ height: 2.5, width: '70%', background: c, borderRadius: 1 }} />
            <div style={{ height: 2.5, width: '85%', background: c, borderRadius: 1 }} />
          </div>
        );
      case 'alertas':
        return (
          <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 2, height: 14, justifyContent: 'center' }}>
            <div style={{ width: 2.5, height: 8, background: c, borderRadius: 1 }} />
            <div style={{ width: 2.5, height: 2.5, background: c, borderRadius: '50%' }} />
          </div>
        );
      case 'reportes':
        return (
          <div style={{ display: 'flex', alignItems: 'flex-end', gap: 2.5, height: 14 }}>
            <div style={{ width: 3, height: 6, background: c, borderRadius: 1 }} />
            <div style={{ width: 3, height: 10, background: c, borderRadius: 1 }} />
            <div style={{ width: 3, height: 14, background: c, borderRadius: 1 }} />
          </div>
        );
      case 'catalogos':
        return (
          <div style={{ display: 'grid', gridTemplateColumns: '6px 6px', gridTemplateRows: '6px 6px', gap: 2 }}>
            <div style={{ background: c, borderRadius: 1.5 }} />
            <div style={{ background: c, borderRadius: 1.5 }} />
            <div style={{ background: c, borderRadius: 1.5 }} />
            <div style={{ background: c, borderRadius: 1.5 }} />
          </div>
        );
      case 'movCancel':
        return (
          <div style={{ position: 'relative', width: 14, height: 14 }}>
            <div style={{ width: 14, height: 14, borderRadius: '50%', border: `2px solid ${c}`, boxSizing: 'border-box' }} />
            <div style={{ position: 'absolute', top: 6, left: -1, width: 16, height: 2, background: c, transform: 'rotate(45deg)', borderRadius: 1 }} />
          </div>
        );
      case 'gestion':
        return (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 3, width: 15 }}>
            <div style={{ position: 'relative', height: 2, background: c, opacity: 0.35, borderRadius: 1 }}>
              <div style={{ position: 'absolute', top: -2, left: 8, width: 5, height: 5, borderRadius: '50%', background: c }} />
            </div>
            <div style={{ position: 'relative', height: 2, background: c, opacity: 0.35, borderRadius: 1 }}>
              <div style={{ position: 'absolute', top: -2, left: 3, width: 5, height: 5, borderRadius: '50%', background: c }} />
            </div>
            <div style={{ position: 'relative', height: 2, background: c, opacity: 0.35, borderRadius: 1 }}>
              <div style={{ position: 'absolute', top: -2, left: 10, width: 5, height: 5, borderRadius: '50%', background: c }} />
            </div>
          </div>
        );
      default:
        return null;
    }
  }

  // size === 'lg' -- version grande (siempre blanca) para las tarjetas de Accesos rapidos
  switch (type) {
    case 'entrada':
      return (
        <div style={{ position: 'relative', width: 16, height: 16 }}>
          <div style={{ position: 'absolute', top: 0, left: 7, width: 2, height: 7, background: 'white', borderRadius: 1 }} />
          <div style={{ position: 'absolute', top: 6, left: 4, width: 0, height: 0, borderLeft: '4.5px solid transparent', borderRight: '4.5px solid transparent', borderTop: '5.5px solid white' }} />
          <div style={{ position: 'absolute', bottom: 0, left: 0, width: 16, height: 2, background: 'white', borderRadius: 1 }} />
        </div>
      );
    case 'salida':
      return (
        <div style={{ position: 'relative', width: 16, height: 16 }}>
          <div style={{ position: 'absolute', bottom: 2, left: 7, width: 2, height: 7, background: 'white', borderRadius: 1 }} />
          <div style={{ position: 'absolute', top: 0, left: 4, width: 0, height: 0, borderLeft: '4.5px solid transparent', borderRight: '4.5px solid transparent', borderBottom: '5.5px solid white' }} />
          <div style={{ position: 'absolute', bottom: 0, left: 0, width: 16, height: 2, background: 'white', borderRadius: 1 }} />
        </div>
      );
    case 'inventario':
      return (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 3.5, width: 16 }}>
          <div style={{ height: 3, width: '100%', background: 'white', borderRadius: 1 }} />
          <div style={{ height: 3, width: '70%', background: 'white', borderRadius: 1 }} />
          <div style={{ height: 3, width: '85%', background: 'white', borderRadius: 1 }} />
        </div>
      );
    case 'alertas':
      return (
        <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 3, height: 16, justifyContent: 'center' }}>
          <div style={{ width: 3, height: 9, background: 'white', borderRadius: 1 }} />
          <div style={{ width: 3, height: 3, background: 'white', borderRadius: '50%' }} />
        </div>
      );
    case 'reportes':
      return (
        <div style={{ display: 'flex', alignItems: 'flex-end', gap: 3, height: 16 }}>
          <div style={{ width: 3.5, height: 7, background: 'white', borderRadius: 1 }} />
          <div style={{ width: 3.5, height: 11, background: 'white', borderRadius: 1 }} />
          <div style={{ width: 3.5, height: 16, background: 'white', borderRadius: 1 }} />
        </div>
      );
    case 'catalogos':
      return (
        <div style={{ display: 'grid', gridTemplateColumns: '7px 7px', gridTemplateRows: '7px 7px', gap: 2.5 }}>
          <div style={{ background: 'white', borderRadius: 1.5 }} />
          <div style={{ background: 'white', borderRadius: 1.5 }} />
          <div style={{ background: 'white', borderRadius: 1.5 }} />
          <div style={{ background: 'white', borderRadius: 1.5 }} />
        </div>
      );
    case 'movCancel':
      return (
        <div style={{ position: 'relative', width: 16, height: 16 }}>
          <div style={{ width: 16, height: 16, borderRadius: '50%', border: '2px solid white', boxSizing: 'border-box' }} />
          <div style={{ position: 'absolute', top: 7, left: -1, width: 18, height: 2, background: 'white', transform: 'rotate(45deg)', borderRadius: 1 }} />
        </div>
      );
    case 'gestion':
      return (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 3.5, width: 17 }}>
          <div style={{ position: 'relative', height: 2, background: 'white', opacity: 0.45, borderRadius: 1 }}>
            <div style={{ position: 'absolute', top: -2, left: 9, width: 6, height: 6, borderRadius: '50%', background: 'white' }} />
          </div>
          <div style={{ position: 'relative', height: 2, background: 'white', opacity: 0.45, borderRadius: 1 }}>
            <div style={{ position: 'absolute', top: -2, left: 3, width: 6, height: 6, borderRadius: '50%', background: 'white' }} />
          </div>
          <div style={{ position: 'relative', height: 2, background: 'white', opacity: 0.45, borderRadius: 1 }}>
            <div style={{ position: 'absolute', top: -2, left: 11, width: 6, height: 6, borderRadius: '50%', background: 'white' }} />
          </div>
        </div>
      );
    default:
      return null;
  }
}
