import { useState } from 'react';
import { useAlmacen } from '../context/AlmacenContext';
import { colors } from '../styles/tokens';

// Nombre por defecto de la clinica para la pantalla de login. rpc_clinica_get
// requiere una sesion valida (fn_session_user), asi que no se puede consultar
// el nombre real antes de iniciar sesion; se deja el mismo valor por defecto
// que dc_script.js usaba en su `state.clinicName`.
const DEFAULT_CLINIC_NAME = 'Clínica Dental Sonrisas';

export default function LoginScreen() {
  const { login } = useAlmacen();
  const [usernameInput, setUsernameInput] = useState('');
  const [password, setPassword] = useState('');
  const [loginError, setLoginError] = useState('');
  const [submitting, setSubmitting] = useState(false);

  const onLogin = async () => {
    if (submitting) return;
    setSubmitting(true);
    setLoginError('');
    try {
      await login(usernameInput, password);
      setPassword('');
      setUsernameInput('');
    } catch (e) {
      setLoginError(e.message || 'No se pudo iniciar sesion.');
    } finally {
      setSubmitting(false);
    }
  };

  const onPasswordKeyDown = (e) => {
    if (e.key === 'Enter') onLogin();
  };

  return (
    <div
      style={{
        minHeight: '100vh',
        background: colors.pageBg,
        fontFamily: "-apple-system,'Segoe UI',Helvetica,Arial,sans-serif",
        color: colors.textPrimary,
      }}
    >
      <div style={{ minHeight: '100vh', display: 'flex' }}>
        <div
          style={{
            flex: 1,
            background: colors.panelDark,
            display: 'flex',
            flexDirection: 'column',
            justifyContent: 'center',
            padding: 60,
            color: 'white',
            position: 'relative',
            overflow: 'hidden',
          }}
        >
          <div style={{ position: 'absolute', width: 420, height: 420, borderRadius: '50%', background: colors.blobLight, top: -160, left: -140 }} />
          <div style={{ position: 'absolute', width: 320, height: 320, borderRadius: '50%', background: colors.blobAccent, bottom: -120, right: -100 }} />
          <div style={{ position: 'relative', display: 'flex', flexDirection: 'column', gap: 18, maxWidth: 420 }}>
            <div
              style={{
                width: 56,
                height: 56,
                borderRadius: 14,
                background: 'oklch(0.3 0.03 255)',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                fontSize: 12,
                fontWeight: 700,
                color: 'oklch(0.85 0.02 255)',
              }}
            >
              Logo
            </div>
            <div style={{ fontSize: 30, fontWeight: 700, lineHeight: 1.2 }}>{DEFAULT_CLINIC_NAME}</div>
            <div style={{ fontSize: 15, color: 'oklch(0.9 0.01 255 / 0.85)', lineHeight: 1.5 }}>
              Control de entradas, salidas y autodespacho del almacén, con trazabilidad de quién retira cada producto.
            </div>
          </div>
        </div>
        <div
          style={{
            width: 440,
            flexShrink: 0,
            background: colors.loginPanelBg,
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            padding: 40,
            boxSizing: 'border-box',
          }}
        >
          <div style={{ width: '100%', maxWidth: 320 }}>
            <div style={{ fontSize: 21, fontWeight: 700, marginBottom: 4 }}>Iniciar sesión</div>
            <div style={{ fontSize: 13.5, color: colors.textMuted, marginBottom: 28 }}>Ingresa con tu usuario y contraseña</div>

            <div style={{ display: 'flex', flexDirection: 'column', gap: 6, marginBottom: 16 }}>
              <label style={{ fontSize: 12, fontWeight: 600, color: colors.textMuted }}>Usuario</label>
              <input
                type="text"
                value={usernameInput}
                onChange={(e) => setUsernameInput(e.target.value)}
                placeholder="Nombre de usuario"
                style={{
                  padding: '12px 14px',
                  borderRadius: 10,
                  border: `1px solid ${colors.borderInput}`,
                  fontSize: 15,
                  outline: 'none',
                  boxSizing: 'border-box',
                }}
              />
            </div>
            <div style={{ display: 'flex', flexDirection: 'column', gap: 6, marginBottom: 12 }}>
              <label style={{ fontSize: 12, fontWeight: 600, color: colors.textMuted }}>Contraseña</label>
              <input
                type="password"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                onKeyDown={onPasswordKeyDown}
                placeholder="••••••"
                style={{
                  padding: '12px 14px',
                  borderRadius: 10,
                  border: `1px solid ${colors.borderInput}`,
                  fontSize: 15,
                  outline: 'none',
                  boxSizing: 'border-box',
                }}
              />
            </div>

            {loginError ? <div style={{ fontSize: 13, color: colors.danger, marginBottom: 12 }}>{loginError}</div> : null}

            <button
              onClick={onLogin}
              disabled={submitting}
              style={{
                width: '100%',
                padding: 13,
                borderRadius: 10,
                border: 'none',
                background: colors.accent,
                color: 'white',
                fontSize: 15,
                fontWeight: 600,
                cursor: submitting ? 'default' : 'pointer',
                marginTop: 6,
                opacity: submitting ? 0.7 : 1,
              }}
            >
              Ingresar
            </button>

            <div style={{ marginTop: 22, fontSize: 11.5, color: colors.textFaint, textAlign: 'center' }}>
              Usuarios de prueba: carlos, luis, ana, pedro, sofia, jorge, miriam — contraseña 12345
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
