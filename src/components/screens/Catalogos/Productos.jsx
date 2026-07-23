import { useEffect, useState } from 'react';
import { useAlmacen } from '../../../context/AlmacenContext';
import { productos, categorias, unidades } from '../../../lib/api';
import { mapProducto } from '../../../lib/mappers';
import { colors, table, tableWrap, th, thRight, td, tdRight, tdMono, tr, badgeStyle, label as labelStyle, inputSm } from '../../../styles/tokens';
import { estadoBadgeColors, exportCSV } from '../../../utils/format';
import Modal from '../../common/Modal';

const emptyForm = { code: '', desc: '', unidad: '', categoria: '', ubicacion: 'Almacen General', min: '5', max: '20' };

export default function Productos({ search, canEdit }) {
  const { showToast } = useAlmacen();
  const [rows, setRows] = useState([]);
  const [categoryOptions, setCategoryOptions] = useState([]);
  const [unidadOptions, setUnidadOptions] = useState([]);
  const [modalOpen, setModalOpen] = useState(false);
  const [mode, setMode] = useState('add');
  const [editingId, setEditingId] = useState(null);
  const [form, setForm] = useState(emptyForm);

  const load = () => {
    productos
      .list('')
      .then((data) => setRows(data.map(mapProducto)))
      .catch(() => {});
  };

  useEffect(() => {
    load();
    categorias.list().then((data) => setCategoryOptions(data)).catch(() => {});
    unidades.list().then((data) => setUnidadOptions(data)).catch(() => {});
  }, []);

  const q = (search || '').toLowerCase();
  const filtered = rows.filter((p) => !q || p.desc.toLowerCase().includes(q) || (p.code || '').toLowerCase().includes(q));

  const openAdd = () => {
    setMode('add');
    setEditingId(null);
    setForm({ ...emptyForm, unidad: unidadOptions[0]?.nombre || '', categoria: categoryOptions[0]?.nombre || '' });
    setModalOpen(true);
  };
  const openEdit = (p) => {
    setMode('edit');
    setEditingId(p.id);
    setForm({ code: p.code, desc: p.desc, unidad: p.unidad, categoria: p.categoria, ubicacion: p.ubicacion, min: String(p.min), max: String(p.max) });
    setModalOpen(true);
  };

  const onSave = async () => {
    if (!form.desc.trim() || !form.min || !form.max) return;
    const catObj = categoryOptions.find((c) => c.nombre === form.categoria);
    const uniObj = unidadOptions.find((u) => u.nombre === form.unidad);
    try {
      if (mode === 'add') {
        await productos.create({
          desc: form.desc.trim(),
          categoriaId: catObj ? catObj.id : null,
          unidadId: uniObj ? uniObj.id : null,
          ubicacion: form.ubicacion,
          min: parseInt(form.min, 10),
          max: parseInt(form.max, 10),
          codigo: form.code.trim(),
        });
        showToast(`Producto agregado: ${form.desc.trim()}`);
      } else {
        await productos.update(editingId, {
          desc: form.desc.trim(),
          categoriaId: catObj ? catObj.id : null,
          unidadId: uniObj ? uniObj.id : null,
          ubicacion: form.ubicacion,
          min: parseInt(form.min, 10),
          max: parseInt(form.max, 10),
        });
        showToast('Producto actualizado');
      }
      setModalOpen(false);
      load();
    } catch (e) {
      showToast('Error: ' + e.message);
    }
  };

  const doToggle = async (p) => {
    try {
      await productos.toggle(p.id);
      showToast(p.activo ? `Producto cancelado: ${p.desc}` : `Producto reactivado: ${p.desc}`);
      load();
    } catch (e) {
      showToast('Error: ' + e.message);
    }
  };

  const onExport = () => {
    exportCSV(
      'productos.csv',
      ['code', 'desc', 'categoria', 'unidad', 'ubicacion', 'min', 'max', 'activo'],
      rows.map((p) => ({ ...p, activo: p.activo ? 'Activo' : 'Cancelado' }))
    );
  };

  return (
    <div>
      <div style={{ display: 'flex', gap: 10, marginBottom: 12 }}>
        {canEdit && (
          <button onClick={openAdd} style={{ padding: '10px 16px', borderRadius: 10, border: 'none', background: colors.dark, color: 'white', fontSize: 13, fontWeight: 600, cursor: 'pointer' }}>
            + Nuevo producto
          </button>
        )}
        <button onClick={onExport} style={{ padding: '10px 16px', borderRadius: 10, border: `1px solid ${colors.borderButton}`, background: 'white', fontSize: 13, fontWeight: 600, cursor: 'pointer', color: colors.textMuted2 }}>
          Exportar CSV
        </button>
      </div>
      <div style={tableWrap}>
        <table style={table}>
          <thead>
            <tr style={{ background: colors.tableHeadBg }}>
              <th style={th}>Código</th>
              <th style={th}>Descripción</th>
              <th style={th}>Categoría</th>
              <th style={th}>Unidad</th>
              <th style={th}>Ubicación</th>
              <th style={thRight}>Mín / Máx</th>
              <th style={th}>Estado</th>
              {canEdit && <th style={thRight}>Acciones</th>}
            </tr>
          </thead>
          <tbody>
            {filtered.map((p) => {
              const st = estadoBadgeColors(p.activo);
              return (
                <tr key={p.id} style={tr}>
                  <td style={tdMono}>{p.code}</td>
                  <td style={{ ...td, fontWeight: 600 }}>{p.desc}</td>
                  <td style={{ ...td, color: colors.textMuted }}>{p.categoria}</td>
                  <td style={{ ...td, color: colors.textMuted }}>{p.unidad}</td>
                  <td style={{ ...td, color: colors.textMuted }}>{p.ubicacion}</td>
                  <td style={{ ...tdRight, color: colors.textMuted }}>
                    {p.min} / {p.max}
                  </td>
                  <td style={td}>
                    <span style={badgeStyle(st.bg, st.fg)}>{p.activo ? 'Activo' : 'Cancelado'}</span>
                  </td>
                  {canEdit && (
                    <td style={{ ...tdRight, whiteSpace: 'nowrap' }}>
                      <button onClick={() => openEdit(p)} style={{ border: 'none', background: 'none', color: colors.accent, fontSize: 12.5, fontWeight: 600, cursor: 'pointer', marginRight: 10 }}>
                        Editar
                      </button>
                      <button onClick={() => doToggle(p)} style={{ border: 'none', background: 'none', color: colors.danger, fontSize: 12.5, fontWeight: 600, cursor: 'pointer' }}>
                        {p.activo ? 'Cancelar' : 'Reactivar'}
                      </button>
                    </td>
                  )}
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>

      {modalOpen && (
        <Modal title={`${mode === 'add' ? 'Agregar' : 'Editar'} producto`} onClose={() => setModalOpen(false)} onSave={onSave}>
          {mode === 'add' && (
            <div>
              <label style={labelStyle}>Código (opcional, se genera si se deja en blanco)</label>
              <input value={form.code} onChange={(e) => setForm({ ...form, code: e.target.value })} style={{ ...inputSm, marginTop: 5 }} />
            </div>
          )}
          <div>
            <label style={labelStyle}>Descripción</label>
            <input value={form.desc} onChange={(e) => setForm({ ...form, desc: e.target.value })} style={{ ...inputSm, marginTop: 5 }} />
          </div>
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 10 }}>
            <div>
              <label style={labelStyle}>Unidad</label>
              <select value={form.unidad} onChange={(e) => setForm({ ...form, unidad: e.target.value })} style={{ ...inputSm, marginTop: 5 }}>
                {unidadOptions.map((u) => (
                  <option key={u.id} value={u.nombre}>
                    {u.nombre}
                  </option>
                ))}
              </select>
            </div>
            <div>
              <label style={labelStyle}>Categoría</label>
              <select value={form.categoria} onChange={(e) => setForm({ ...form, categoria: e.target.value })} style={{ ...inputSm, marginTop: 5 }}>
                {categoryOptions.map((c) => (
                  <option key={c.id} value={c.nombre}>
                    {c.nombre}
                  </option>
                ))}
              </select>
            </div>
          </div>
          <div>
            <label style={labelStyle}>Ubicación</label>
            <input value={form.ubicacion} onChange={(e) => setForm({ ...form, ubicacion: e.target.value })} style={{ ...inputSm, marginTop: 5 }} />
          </div>
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 10 }}>
            <div>
              <label style={labelStyle}>Stock mínimo</label>
              <input type="number" value={form.min} onChange={(e) => setForm({ ...form, min: e.target.value })} style={{ ...inputSm, marginTop: 5 }} />
            </div>
            <div>
              <label style={labelStyle}>Stock máximo</label>
              <input type="number" value={form.max} onChange={(e) => setForm({ ...form, max: e.target.value })} style={{ ...inputSm, marginTop: 5 }} />
            </div>
          </div>
        </Modal>
      )}
    </div>
  );
}
