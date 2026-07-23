import { useEffect, useState } from 'react';
import { useAlmacen } from '../../context/AlmacenContext';
import { productos, proveedores, movimientos } from '../../lib/api';
import { mapProducto, mapProveedor } from '../../lib/mappers';
import { colors, card, label as labelStyle, input, primaryButton, darkButton, ghostButton } from '../../styles/tokens';
import { money } from '../../utils/format';

function randKey() {
  return Math.random().toString(36).slice(2);
}

export default function Entrada() {
  const { currentUser, showToast } = useAlmacen();

  const [products, setProducts] = useState([]);
  const [providersList, setProvidersList] = useState([]);

  const [providerSel, setProviderSel] = useState('');
  const [codeIn, setCodeIn] = useState('');
  const [qtyIn, setQtyIn] = useState('1');
  const [costIn, setCostIn] = useState('');
  const [scanMatch, setScanMatch] = useState(null);
  const [scanError, setScanError] = useState('');
  const [cart, setCart] = useState([]);

  useEffect(() => {
    productos.list('').then((rows) => setProducts(rows.map(mapProducto))).catch(() => {});
    proveedores.list('').then((rows) => setProvidersList(rows.map(mapProveedor))).catch(() => {});
  }, []);

  const providersActive = providersList.filter((p) => p.activo);

  const productByCode = (code) => products.find((p) => p.activo && p.code === (code || '').trim());

  const doBuscar = () => {
    const p = productByCode(codeIn);
    if (!p) {
      setScanMatch(null);
      setScanError('Código no encontrado. Verifica o captúralo manualmente.');
      return;
    }
    setScanMatch(p);
    setScanError('');
    setQtyIn('1');
    setCostIn('');
  };

  const onCodeKeyDown = (e) => {
    if (e.key === 'Enter') doBuscar();
  };

  const onAddCart = () => {
    if (!scanMatch) return;
    if (!providerSel) {
      setScanError('Selecciona un proveedor antes de agregar productos.');
      return;
    }
    const qty = parseInt(qtyIn, 10) || 0;
    const cost = parseFloat(costIn) || 0;
    if (qty <= 0) {
      setScanError('Ingresa una cantidad válida.');
      return;
    }
    if (cost <= 0) {
      setScanError('Ingresa un costo unitario válido.');
      return;
    }
    setCart(cart.concat([{ key: randKey(), code: scanMatch.code, desc: scanMatch.desc, qty, cost, productoId: scanMatch.id }]));
    setCodeIn('');
    setQtyIn('1');
    setCostIn('');
    setScanMatch(null);
    setScanError('');
  };

  const removeFromCart = (key) => setCart(cart.filter((r) => r.key !== key));
  const cartTotal = cart.reduce((a, r) => a + r.cost * r.qty, 0);

  const onRegistrar = async () => {
    if (cart.length === 0) return;
    try {
      const proveedor = providersList.find((p) => p.razonSocial === providerSel);
      const items = cart.map((r) => ({ producto_id: r.productoId, cantidad: r.qty, costo_unitario: r.cost }));
      const data = await movimientos.registrar({ tipo: 'Entrada', proveedorId: proveedor ? proveedor.id : null, items });
      setCart([]);
      setProviderSel('');
      showToast(`Entrada registrada: ${data.folio}`);
    } catch (e) {
      setScanError(e.message);
    }
  };

  return (
    <div>
      <div style={{ marginBottom: 20 }}>
        <div style={{ fontSize: 22, fontWeight: 700 }}>Registrar entrada</div>
        <div style={{ fontSize: 14, color: colors.textMuted, marginTop: 2 }}>Solo el Almacenista puede registrar compras y entradas</div>
      </div>
      <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 20, alignItems: 'start' }}>
        <div style={card}>
          <div style={{ fontSize: 12, fontWeight: 700, color: colors.textMuted, textTransform: 'uppercase', letterSpacing: '0.05em', marginBottom: 14 }}>
            Usuario en sesión: {currentUser.nombre}
          </div>

          <label style={labelStyle}>Proveedor</label>
          <select
            value={providerSel}
            onChange={(e) => setProviderSel(e.target.value)}
            style={{ width: '100%', padding: '12px 14px', borderRadius: 10, border: `1px solid ${colors.borderInput}`, fontSize: 14.5, marginTop: 6, marginBottom: 16, boxSizing: 'border-box' }}
          >
            <option value="">Selecciona un proveedor</option>
            {providersActive.map((p) => (
              <option key={p.id} value={p.razonSocial}>
                {p.razonSocial}
              </option>
            ))}
          </select>

          <label style={labelStyle}>Código de producto</label>
          <div style={{ display: 'flex', gap: 8, marginTop: 6, marginBottom: 14 }}>
            <input
              value={codeIn}
              onChange={(e) => setCodeIn(e.target.value)}
              onKeyDown={onCodeKeyDown}
              placeholder="Escanea o escribe el código"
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
                  {scanMatch.unidad} · {scanMatch.categoria}
                </div>
              </div>

              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 12, marginBottom: 16 }}>
                <div>
                  <label style={labelStyle}>Costo unitario</label>
                  <input type="number" value={costIn} onChange={(e) => setCostIn(e.target.value)} style={{ ...input, marginTop: 6 }} />
                </div>
                <div>
                  <label style={labelStyle}>Cantidad</label>
                  <input type="number" value={qtyIn} onChange={(e) => setQtyIn(e.target.value)} min="1" style={{ ...input, marginTop: 6 }} />
                </div>
              </div>

              <button onClick={onAddCart} style={{ ...darkButton, width: '100%' }}>
                Agregar al carrito
              </button>
            </>
          ) : null}
        </div>

        <div style={card}>
          <div style={{ fontSize: 14, fontWeight: 700, marginBottom: 12 }}>Carrito de esta compra</div>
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
                        {row.code} · {row.qty} × {money(row.cost)} = {money(row.cost * row.qty)}
                      </div>
                    </div>
                    <button onClick={() => removeFromCart(row.key)} style={{ border: 'none', background: 'none', color: colors.danger, fontSize: 12.5, fontWeight: 600, cursor: 'pointer' }}>
                      Quitar
                    </button>
                  </div>
                ))}
              </div>
              <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 14, fontWeight: 700, marginBottom: 16 }}>
                <span>Total de la compra</span>
                <span>{money(cartTotal)}</span>
              </div>
              <button onClick={onRegistrar} style={{ ...primaryButton, width: '100%', marginBottom: 8 }}>
                Registrar entrada completa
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
