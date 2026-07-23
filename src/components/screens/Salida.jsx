import { useEffect, useState } from 'react';
import { useAlmacen } from '../../context/AlmacenContext';
import { productos, inventario, movimientos } from '../../lib/api';
import { mapProducto, mapInventario } from '../../lib/mappers';
import { colors, card, label as labelStyle, input, primaryButton, darkButton, ghostButton } from '../../styles/tokens';

function randKey() {
  return Math.random().toString(36).slice(2);
}

export default function Salida() {
  const { currentUser, showToast, logout } = useAlmacen();

  const [products, setProducts] = useState([]);
  const [existenciaByCode, setExistenciaByCode] = useState({});

  const [codeOut, setCodeOut] = useState('');
  const [qtyOut, setQtyOut] = useState('1');
  const [scanMatch, setScanMatch] = useState(null);
  const [scanError, setScanError] = useState('');
  const [cart, setCart] = useState([]);

  const loadCatalog = () => {
    Promise.all([productos.list(''), inventario.list('')])
      .then(([prodRows, invRows]) => {
        setProducts(prodRows.map(mapProducto));
        const map = {};
        invRows.map(mapInventario).forEach((r) => {
          map[r.code] = r.existencia;
        });
        setExistenciaByCode(map);
      })
      .catch(() => {});
  };

  useEffect(() => {
    loadCatalog();
  }, []);

  const productByCode = (code) => products.find((p) => p.activo && p.code === (code || '').trim());

  const doBuscar = () => {
    const p = productByCode(codeOut);
    if (!p) {
      setScanMatch(null);
      setScanError('Código no encontrado. Verifica o captúralo manualmente.');
      return;
    }
    setScanMatch(p);
    setScanError('');
    setQtyOut('1');
  };

  const onCodeKeyDown = (e) => {
    if (e.key === 'Enter') doBuscar();
  };

  const onAddCart = () => {
    if (!scanMatch) return;
    const qty = parseInt(qtyOut, 10) || 0;
    const existencia = existenciaByCode[scanMatch.code] || 0;
    if (qty <= 0) {
      setScanError('Ingresa una cantidad válida.');
      return;
    }
    if (qty > existencia) {
      setScanError(`Solo hay ${existencia} en existencia.`);
      return;
    }
    setCart(cart.concat([{ key: randKey(), code: scanMatch.code, desc: scanMatch.desc, qty, productoId: scanMatch.id }]));
    setCodeOut('');
    setQtyOut('1');
    setScanMatch(null);
    setScanError('');
  };

  const removeFromCart = (key) => setCart(cart.filter((r) => r.key !== key));
  const cartTotalQty = cart.reduce((a, r) => a + r.qty, 0);

  const onRegistrar = async () => {
    if (cart.length === 0) return;
    try {
      const items = cart.map((r) => ({ producto_id: r.productoId, cantidad: r.qty }));
      const data = await movimientos.registrar({ tipo: 'Salida', items });
      setCart([]);
      showToast(`Salida registrada: ${data.folio}`);
      loadCatalog();
      if (currentUser.rol === 'Operador') {
        setTimeout(() => logout(), 1600);
      }
    } catch (e) {
      setScanError(e.message);
    }
  };

  return (
    <div>
      <div style={{ marginBottom: 20 }}>
        <div style={{ fontSize: 22, fontWeight: 700 }}>Registrar salida — Autodespacho</div>
        <div style={{ fontSize: 14, color: colors.textMuted, marginTop: 2 }}>Escanea el código o escríbelo manualmente</div>
      </div>
      <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 20, alignItems: 'start' }}>
        <div style={card}>
          <div style={{ fontSize: 12, fontWeight: 700, color: colors.textMuted, textTransform: 'uppercase', letterSpacing: '0.05em', marginBottom: 14 }}>
            Usuario en sesión: {currentUser.nombre}
          </div>

          <label style={labelStyle}>Código de producto</label>
          <div style={{ display: 'flex', gap: 8, marginTop: 6, marginBottom: 14 }}>
            <input
              value={codeOut}
              onChange={(e) => setCodeOut(e.target.value)}
              onKeyDown={onCodeKeyDown}
              placeholder="Escanea o escribe el código"
              autoFocus
              style={{ flex: 1, padding: '14px 16px', borderRadius: 10, border: `1px solid ${colors.borderInput}`, fontSize: 16, fontFamily: "'SFMono-Regular',Consolas,monospace", boxSizing: 'border-box', outline: 'none' }}
            />
            <button onClick={doBuscar} style={{ padding: '0 18px', borderRadius: 10, border: 'none', background: colors.navIconIdleBg, fontWeight: 600, fontSize: 13.5, cursor: 'pointer', color: colors.textMuted2 }}>
              Buscar
            </button>
          </div>

          {scanError ? <div style={{ fontSize: 13, color: colors.danger, marginBottom: 14 }}>{scanError}</div> : null}

          {scanMatch ? (
            <>
              <div style={{ background: colors.tableHeadBg, border: `1px solid ${colors.border}`, borderRadius: 10, padding: '14px 16px', marginBottom: 16 }}>
                <div style={{ fontSize: 14.5, fontWeight: 700 }}>{scanMatch.desc}</div>
                <div style={{ fontSize: 12.5, color: colors.textMuted, marginTop: 2 }}>
                  {scanMatch.unidad} · {scanMatch.categoria} · {scanMatch.ubicacion}
                </div>
                <div style={{ fontSize: 13, marginTop: 8 }}>
                  Existencia actual: <b>{(existenciaByCode[scanMatch.code] || 0) + ' ' + (scanMatch.unidad || '').toLowerCase() + '(s)'}</b>
                </div>
              </div>

              <label style={labelStyle}>Cantidad</label>
              <input
                type="number"
                value={qtyOut}
                onChange={(e) => setQtyOut(e.target.value)}
                min="1"
                style={{ ...input, marginTop: 6, marginBottom: 16 }}
              />

              <button onClick={onAddCart} style={{ ...darkButton, width: '100%' }}>
                Agregar al carrito
              </button>
            </>
          ) : null}
        </div>

        <div style={card}>
          <div style={{ fontSize: 14, fontWeight: 700, marginBottom: 12 }}>Carrito de esta visita</div>
          {cart.length === 0 ? (
            <div style={{ fontSize: 13.5, color: colors.textMuted3, padding: '24px 0', textAlign: 'center' }}>Aún no hay productos agregados</div>
          ) : (
            <>
              <div style={{ display: 'flex', flexDirection: 'column', gap: 10, marginBottom: 16 }}>
                {cart.map((row) => (
                  <div key={row.key} style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', borderBottom: `1px solid ${colors.borderLighter}`, paddingBottom: 10 }}>
                    <div>
                      <div style={{ fontSize: 13.5, fontWeight: 600 }}>{row.desc}</div>
                      <div style={{ fontSize: 12, color: colors.textMuted }}>
                        {row.code} · cantidad {row.qty}
                      </div>
                    </div>
                    <button onClick={() => removeFromCart(row.key)} style={{ border: 'none', background: 'none', color: colors.danger, fontSize: 12.5, fontWeight: 600, cursor: 'pointer' }}>
                      Quitar
                    </button>
                  </div>
                ))}
              </div>
              <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 14, fontWeight: 700, marginBottom: 16 }}>
                <span>Total de piezas</span>
                <span>{cartTotalQty}</span>
              </div>
              <button onClick={onRegistrar} style={{ ...primaryButton, width: '100%', marginBottom: 8 }}>
                Registrar salida completa
              </button>
              <button onClick={() => setCart([])} style={{ ...ghostButton, width: '100%' }}>
                Vaciar carrito
              </button>
            </>
          )}
        </div>
      </div>
    </div>
  );
}
