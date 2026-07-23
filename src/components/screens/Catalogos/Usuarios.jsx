import { useEffect, useState } from 'react';
import { useAlmacen } from '../../../context/AlmacenContext';
import { usuarios } from '../../../lib/api';
import { mapUsuario } from '../../../lib/mappers';
import { colors, ROLE_COLORS, table, tableWrap, th, thRight, td, tdRight, tr, badgeStyle, label as labelStyle, inputSm } from '../../../styles/tokens';
import { estadoBadgeColors, exportCSV } from '../../../utils/format';
import Modal from '../../common/Modal';

const emptyForm = { nombre: '', rol: 'Operador', area: '', password: '' };

export default function Usuarios({ search }) {
  const { showToast } = useAlmacen();
  const [rows, setRows] = useState([]);
  const [modalOpen, setModalOpen] = useState(false);
  const [mode, setMode] = useState('add');
  const [editingId, setEditingId] = useState(null);
  const [form, setForm] = useState(emptyForm);

  const load = () => {
    usuarios
      .list('')
      .then((data) => setRows(data.map(mapUsuario)))
      .catch(() => {});
  };

  useEffect(() => {
    load();
  }, []);

  const q = (search || '').toLowerCase();
  const filtered = rows.filter((u) => !q || u.nombre.toLowerCase().includes(q));

  const openAdd = () => {
    setMode('add');
    setEditingId(null);
    setForm({ ...emptyForm, password: '12345' });
    setModalOpen(true);
  };
  const openEdit = (u) => {
    setMode('edit');
    setEditingId(u.id);
    setForm({ nombre: u.nombre, rol: u.rol, area: u.area, password: '' });
    setModalOpen(true);
  };

  const onSave = async () => {
    if (!form.nombre.trim() || !form.area.trim()) return;
    try {
      if (mode === 'add') {
        if (!form.password.trim()) return;
        const login = form.nombre.trim().toLowerCase().replace(/[^a-z]/g, '');
        await usuarios.create({ login, nombre: form.nombre.trim(), rol: form.rol, area: form.area.trim(), password: form.password.trim() || '12345' });
        showToast(`Usuario agregado: ${form.nombre.trim()}`);
      } else {
        await usuarios.update(editingId, { nombre: form.nombre.trim(), rol: form.rol, area: form.area.trim(), password: form.password.trim() || null });
        showToast('Usuario actualizado');
      }
      setModalOpen(false);
      load();
    } catch (e) {
      showToast('Error: ' + e.message);
    }
  };

  const doToggle = async (u) => {
    try {
      await usuarios.toggle(u.id);
      showToast(u.activo ? `Usuario cancelado: ${u.nombre}` : `Usuario reactivado: ${u.nombre}`);
      load();
    } catch (e) {
      showToast('Error: ' + e.message);
    }
  };

  const onExport = () => {
    exportCSV('usuarios.csv', ['login', 'nombre', 'rol', 'area', 'activo'], rows.map((u) => ({ ...u, activo: u.activo ? 'Activo' : 'Cancelado' })));
  };

  return (
    <div>
      <div style={{ display: 'flex', gap: 10, marginBottom: 12 }}>
        <button onClick={openAdd} style={{ padding: '10px 16px', borderRadius: 10, border: 'none', background: colors.dark, color: 'white', fontSize: 13, fontWeight: 600, cursor: 'pointer' }}>
          + Nuevo usuario
        </button>
        <button onClick={onExport} style={{ padding: '10px 16px', borderRadius: 10, border: `1px solid ${colors.borderButton}`, background: 'white', fontSize: 13, fontWeight: 600, cursor: 'pointer', color: colors.textMuted2 }}>
          Exportar CSV
        </button>
      </div>
      <div style={tableWrap}>
        <table style={table}>
          <thead>
            <tr style={{ background: colors.tableHeadBg }}>
              <th style={th}>Nombre</th>
              <th style={th}>Rol</th>
              <th style={th}>Área</th>
              <th style={th}>Estado</th>
              <th style={thRight}>Acciones</th>
            </tr>
          </thead>
          <tbody>
            {filtered.map((u) => {
              const rc = ROLE_COLORS[u.rol];
              const st = estadoBadgeColors(u.activo);
              return (
                <tr key={u.id} style={tr}>
                  <td style={{ ...td, fontWeight: 600 }}>{u.nombre}</td>
                  <td style={td}>
                    <span style={badgeStyle(rc.bg, rc.fg)}>{u.rol}</span>
                  </td>
                  <td style={{ ...td, color: colors.textMuted }}>{u.area}</td>
                  <td style={td}>
                    <span style={badgeStyle(st.bg, st.fg)}>{u.activo ? 'Activo' : 'Cancelado'}</span>
                  </td>
                  <td style={{ ...tdRight, whiteSpace: 'nowrap' }}>
                    <button onClick={() => openEdit(u)} style={{ border: 'none', background: 'none', color: colors.accent, fontSize: 12.5, fontWeight: 600, cursor: 'pointer', marginRight: 10 }}>
                      Editar
                    </button>
                    <button onClick={() => doToggle(u)} style={{ border: 'none', background: 'none', color: colors.danger, fontSize: 12.5, fontWeight: 600, cursor: 'pointer' }}>
                      {u.activo ? 'Cancelar' : 'Reactivar'}
                    </button>
                  </td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>

      {modalOpen && (
        <Modal title={`${mode === 'add' ? 'Agregar' : 'Editar'} usuario`} onClose={() => setModalOpen(false)} onSave={onSave} maxWidth={400}>
          <div>
            <label style={labelStyle}>Nombre completo</label>
            <input value={form.nombre} onChange={(e) => setForm({ ...form, nombre: e.target.value })} style={{ ...inputSm, marginTop: 5 }} />
          </div>
          <div>
            <label style={labelStyle}>Rol</label>
            <select value={form.rol} onChange={(e) => setForm({ ...form, rol: e.target.value })} style={{ ...inputSm, marginTop: 5 }}>
              <option value="Operador">Operador</option>
              <option value="Almacenista">Almacenista</option>
              <option value="Administrador">Administrador</option>
            </select>
          </div>
          <div>
            <label style={labelStyle}>Área</label>
            <input value={form.area} onChange={(e) => setForm({ ...form, area: e.target.value })} style={{ ...inputSm, marginTop: 5 }} />
          </div>
          <div>
            <label style={labelStyle}>Contraseña</label>
            <input value={form.password} onChange={(e) => setForm({ ...form, password: e.target.value })} style={{ ...inputSm, marginTop: 5 }} placeholder={mode === 'edit' ? 'Dejar en blanco para no cambiar' : ''} />
          </div>
        </Modal>
      )}
    </div>
  );
}
