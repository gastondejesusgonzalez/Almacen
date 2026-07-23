import { colors } from '../../styles/tokens';

export default function Modal({ title, onClose, onSave, saveLabel = 'Guardar', maxWidth = 440, children }) {
  return (
    <div
      style={{
        position: 'fixed',
        inset: 0,
        background: colors.overlay,
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        zIndex: 60,
        padding: 20,
      }}
    >
      <div style={{ background: 'white', borderRadius: 16, padding: 26, width: '100%', maxWidth, boxSizing: 'border-box' }}>
        <div style={{ fontSize: 17, fontWeight: 700, marginBottom: 16 }}>{title}</div>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>{children}</div>
        <div style={{ display: 'flex', gap: 10, marginTop: 20 }}>
          <button
            onClick={onClose}
            style={{
              flex: 1,
              padding: 12,
              borderRadius: 9,
              border: `1px solid ${colors.borderButton}`,
              background: 'white',
              fontSize: 13.5,
              fontWeight: 600,
              cursor: 'pointer',
              color: colors.textMuted2,
            }}
          >
            Cancelar
          </button>
          <button
            onClick={onSave}
            style={{
              flex: 1,
              padding: 12,
              borderRadius: 9,
              border: 'none',
              background: colors.accent,
              color: 'white',
              fontSize: 13.5,
              fontWeight: 700,
              cursor: 'pointer',
            }}
          >
            {saveLabel}
          </button>
        </div>
      </div>
    </div>
  );
}
