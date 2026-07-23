import { useEffect, useState } from 'react';
import { useAlmacen } from '../../../context/AlmacenContext';
import { proveedores } from '../../../lib/api';
import { mapProveedor } from '../../../lib/mappers';
import { colors, table, tableWrap, th, thRight, td, tdRight, tdMono, tr, badgeStyle, label as labelStyle, inputSm } from '../../../styles/tokens';
import { estadoBadgeColors, exportCSV } from '../../../utils/format';
import Modal from '../../common/Modal';

const emptyForm = { razonSocial: '', representante: '', telefono: '', email: '' };

export default function Proveedores({ search, canEdit }) {
  const { showToast } = useAlmacen();
  const [rows, setRows] = useState([]);
  const [modalOpen, setModalOpen] = useState(false);
  const [mode, setMode] = useState('add');
  const [editingId, setEditingId] = useState(null);
  const [form, setForm] = useState(emptyForm);

  const load = () => {
    proveedores
      .list('')
      .then((data) => setRows(data.map(mapProveedor)))
      .catch(() => {});
  };

  useEffect(() => {
    load();
  }, []);

  const q = (search || '').toLowerCase();
  const filtered = rows.filter((p) => !q || p.razonSocial.toLowerCase().includes(q));

  const openAdd = () => {
    setMode('add');
    setEditingId(null);
    setForm(emptyForm);
    setModalOpen(true);
  };
  const openEdit = (p) => {
    setMode('edit');
    setEditingId(p.id);
    setForm({ razonSocial: p.razonSocial, representante: p.representante, telefono: p.telefono, email: p.email });
    setModalOpen(true);
  };

  const onSave = async () => {
    if (!form.razonSocial.trim()) return;
    try {
      if (mode === 'add') {
        await proveedores.create(form);
        showToast(`Proveedor agregado: ${form.razonSocial.trim()}`);
      } else {
        await proveedores.update(editingId, form);
        showToast('Proveedor actualizado');
      }
      setModalOpen(false);
      load();
    } catch (e) {
      showToast('Error: ' + e.message);
    }
  };

  const doToggle = async (p) => {
    try {
      await proveedores.toggle(p.id);
      showToast(p.activo ? `Proveedor cancelado: ${p.razonSocial}` : `Proveedor reactivado: ${p.razonSocial}`);
      load();
    } catch (e) {
      showToast('Error: ' + e.message);
    }
  };

  const onExport = () => {
    exportCSV('proveedores.csv', ['code', 'razonSocial', 'representante', 'telefono', 'email', 'activo'], rows.map((p) => ({ ...p, activo: p.activo ? 'Activo' : 'Cancelado' })));
  };

  return (
    <div>
      <div style={{ display: 'flex', gap: 10, marginBottom: 12 }}>
        {canEdit && (
          <button onClick={openAdd} style={{ padding: '10px 16px', borderRadius: 10, border: 'none', background: colors.dark, color: 'white', fontSize: 13, fontWeight: 600, cursor: 'pointer' }}>
            + Nuevo proveedor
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
              <th style={th}>Razón social</th>
              <th style={th}>Representante</th>
              <th style={th}>Teléfono</th>
              <th style={th}>Email</th>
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
                  <td style={{ ...td, fontWeight: 600 }}>{p.razonSocial}</td>
                  <td style={{ ...td, color: colors.textMuted }}>{p.representante}</td>
                  <td style={{ ...td, color: colors.textMuted }}>{p.telefono}</td>
                  <td style={{ ...td, color: colors.textMuted }}>{p.email}</td>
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
        <Modal title={`${mode === 'add' ? 'Agregar' : 'Editar'} proveedor`} onClose={() => setModalOpen(false)} onSave={onSave}>
          <div>
            <label style={labelStyle}>Razón social</label>
            <input value={form.razonSocial} onChange={(e) => setForm({ ...form, razonSocial: e.target.value })} style={{ ...inputSm, marginTop: 5 }} />
          </div>
          <div>
            <label style={labelStyle}>Representante</label>
            <input value={form.representante} onChange={(e) => setForm({ ...form, representante: e.target.value })} style={{ ...inputSm, marginTop: 5 }} />
          </div>
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 10 }}>
            <div>
              <label style={labelStyle}>Teléfono</label>
              <input value={form.telefono} onChange={(e) => setForm({ ...form, telefono: e.target.value })} style={{ ...inputSm, marginTop: 5 }} />
            </div>
            <div>
              <label style={labelStyle}>Email</label>
              <input value={form.email} onChange={(e) => setForm({ ...form, email: e.target.value })} style={{ ...inputSm, marginTop: 5 }} />
            </div>
          </div>
        </Modal>
      )}
    </div>
  );
}
