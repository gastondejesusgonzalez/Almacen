import { useEffect, useRef, useState } from 'react';
import { useAlmacen } from '../../context/AlmacenContext';
import { clinica } from '../../lib/api';
import { colors, card, label as labelStyle, input } from '../../styles/tokens';

export default function Gestion({ clinicName, setClinicName }) {
  const { showToast } = useAlmacen();
  const [nombre, setNombre] = useState(clinicName || '');
  const [direccion, setDireccion] = useState('');
  const [telefono, setTelefono] = useState('');
  const [loaded, setLoaded] = useState(false);
  const saveTimer = useRef(null);

  useEffect(() => {
    clinica
      .get()
      .then((c) => {
        setNombre(c.nombre || '');
        setDireccion(c.direccion || '');
        setTelefono(c.telefono || '');
        setLoaded(true);
      })
      .catch(() => setLoaded(true));
    return () => clearTimeout(saveTimer.current);
  }, []);

  const save = async (next) => {
    try {
      await clinica.update({ nombre: next.nombre, direccion: next.direccion, telefono: next.telefono });
      setClinicName(next.nombre);
      showToast('Datos de la clínica actualizados');
    } catch (e) {
      showToast('Error: ' + e.message);
    }
  };

  const scheduleSave = (next) => {
    if (!loaded) return;
    clearTimeout(saveTimer.current);
    saveTimer.current = setTimeout(() => save(next), 600);
  };

  const onNombreChange = (e) => {
    const v = e.target.value;
    setNombre(v);
    scheduleSave({ nombre: v, direccion, telefono });
  };
  const onDireccionChange = (e) => {
    const v = e.target.value;
    setDireccion(v);
    scheduleSave({ nombre, direccion: v, telefono });
  };
  const onTelefonoChange = (e) => {
    const v = e.target.value;
    setTelefono(v);
    scheduleSave({ nombre, direccion, telefono: v });
  };

  return (
    <div>
      <div style={{ marginBottom: 20 }}>
        <div style={{ fontSize: 22, fontWeight: 700 }}>Gestión del sistema</div>
        <div style={{ fontSize: 14, color: colors.textMuted, marginTop: 2 }}>Datos de la clínica y logo del sistema</div>
      </div>
      <div style={{ display: 'grid', gridTemplateColumns: '200px 1fr', gap: 28, alignItems: 'start', maxWidth: 720 }}>
        <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 10 }}>
          <div
            style={{
              width: 160,
              height: 160,
              borderRadius: 16,
              background: colors.navIconIdleBg,
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              fontSize: 13,
              color: colors.textMuted,
              textAlign: 'center',
              padding: 12,
              boxSizing: 'border-box',
            }}
          >
            Arrastra el logo aquí
          </div>
          <div style={{ fontSize: 12, color: colors.textMuted, textAlign: 'center' }}>Se muestra en el encabezado y en el inicio de sesión</div>
        </div>
        <div style={{ ...card, display: 'flex', flexDirection: 'column', gap: 16 }}>
          <div>
            <label style={labelStyle}>Nombre de la clínica</label>
            <input value={nombre} onChange={onNombreChange} style={{ ...input, marginTop: 6, fontSize: 15 }} />
          </div>
          <div>
            <label style={labelStyle}>Dirección</label>
            <input value={direccion} onChange={onDireccionChange} style={{ ...input, marginTop: 6, fontSize: 14.5 }} />
          </div>
          <div>
            <label style={labelStyle}>Teléfono</label>
            <input value={telefono} onChange={onTelefonoChange} style={{ ...input, marginTop: 6, fontSize: 14.5 }} />
          </div>
          <div style={{ fontSize: 12, color: colors.textMuted3 }}>Los cambios se reflejan de inmediato en todas las pantallas.</div>
        </div>
      </div>
    </div>
  );
}
