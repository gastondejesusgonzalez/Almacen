import { colors } from '../../styles/tokens';

export default function Toast({ message }) {
  if (!message) return null;
  return (
    <div
      style={{
        position: 'fixed',
        bottom: 24,
        right: 24,
        background: colors.toastBg,
        color: 'white',
        padding: '14px 20px',
        borderRadius: 10,
        fontSize: 13.5,
        fontWeight: 600,
        boxShadow: '0 12px 30px -10px oklch(0.2 0.02 255 / 0.5)',
        zIndex: 50,
      }}
    >
      {message}
    </div>
  );
}
