import { useEffect, useState } from 'react';
import { useAlmacen } from '../../../context/AlmacenContext';
import { categorias, unidades } from '../../../lib/api';
import { colors } from '../../../styles/tokens';

// Pestanas "Categorias" y "Unidades" del catalogo: comparten la misma forma
// (lista de chips + input para agregar), solo cambia el endpoint (`kind`).
export default function CategoriasUnidades({ kind }) {
  const { showToast } = useAlmacen();
  const api = kind === 'categorias' ? categorias : unidades;
  const nounSingular = kind === 'categorias' ? 'categoría' : 'unidad de medida';
  const placeholder = kind === 'categorias' ? 'Nueva categoría' : 'Nueva unidad de medida';

  const [rows, setRows] = useState([]);
  const [newInput, setNewInput] = useState('');

  const load = () => {
    api.list().then(setRows).catch(() => {});
  };

  useEffect(() => {
    load();
    setNewInput('');
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [kind]);

  const onAdd = async () => {
    const v = newInput.trim();
    if (!v || rows.some((r) => r.nombre === v)) return;
    try {
      await api.create(v);
      setNewInput('');
      load();
    } catch (e) {
      showToast('Error: ' + e.message);
    }
  };

  const onRemove = async (row) => {
    try {
      await api.remove(row.id);
      load();
    } catch (e) {
      showToast(`No se puede quitar "${row.nombre}": ${e.message}`);
    }
  };

  return (
    <div>
      <div style={{ display: 'flex', gap: 8, marginBottom: 16 }}>
        <input
          value={newInput}
          onChange={(e) => setNewInput(e.target.value)}
          placeholder={placeholder}
          style={{ padding: '10px 14px', borderRadius: 10, border: `1px solid ${colors.borderInput}`, fontSize: 13.5, minWidth: 220, boxSizing: 'border-box', outline: 'none' }}
        />
        <button onClick={onAdd} style={{ padding: '10px 16px', borderRadius: 10, border: 'none', background: colors.dark, color: 'white', fontSize: 13, fontWeight: 600, cursor: 'pointer' }}>
          + Agregar
        </button>
      </div>
      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 10 }}>
        {rows.map((r) => (
          <div key={r.id} style={{ display: 'flex', alignItems: 'center', gap: 8, background: 'white', border: `1px solid ${colors.border}`, borderRadius: 999, padding: '8px 8px 8px 16px', fontSize: 13.5, fontWeight: 600 }}>
            <span>{r.nombre}</span>
            <button
              onClick={() => onRemove(r)}
              title={`Quitar ${nounSingular}`}
              style={{ border: 'none', background: colors.chipBg, borderRadius: '50%', width: 22, height: 22, color: colors.danger, cursor: 'pointer', fontSize: 13, lineHeight: 1 }}
            >
              ×
            </button>
          </div>
        ))}
      </div>
    </div>
  );
}
