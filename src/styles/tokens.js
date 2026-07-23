// Tokens de diseno compartidos, tomados literal de los valores oklch(...) usados
// en sistema_almacen.dc.html, para no repetir los mismos strings por todas partes.

export const colors = {
  pageBg: 'oklch(0.97 0.006 250)',
  textPrimary: 'oklch(0.22 0.02 255)',
  panelDark: 'oklch(0.22 0.03 255)',
  blobLight: 'oklch(0.3 0.05 255 / 0.5)',
  blobAccent: 'oklch(0.5 0.14 250 / 0.35)',
  loginPanelBg: 'oklch(0.99 0.003 250)',
  accent: 'oklch(0.5 0.14 250)',
  dark: 'oklch(0.22 0.02 255)',
  border: 'oklch(0.9 0.01 250)',
  borderLighter: 'oklch(0.94 0.008 250)',
  borderInput: 'oklch(0.85 0.01 250)',
  borderButton: 'oklch(0.88 0.01 250)',
  textMuted: 'oklch(0.5 0.02 255)',
  textMuted2: 'oklch(0.4 0.02 255)',
  textMuted3: 'oklch(0.55 0.02 255)',
  textFaint: 'oklch(0.6 0.02 255)',
  danger: 'oklch(0.55 0.19 25)',
  navActiveBg: 'oklch(0.94 0.03 250)',
  navActiveText: 'oklch(0.4 0.14 250)',
  navInactiveText: 'oklch(0.32 0.02 255)',
  navIconIdleBg: 'oklch(0.95 0.006 250)',
  navIconIdleColor: 'oklch(0.5 0.02 255)',
  tableHeadBg: 'oklch(0.98 0.006 250)',
  chipBg: 'oklch(0.95 0.006 250)',
  cardBorderHover: 'oklch(0.8 0.02 255)',
  overlay: 'oklch(0.2 0.02 255 / 0.45)',
  toastBg: 'oklch(0.22 0.02 255)',
};

export const ROLE_COLORS = {
  Almacenista: { bg: 'oklch(0.94 0.03 250)', fg: 'oklch(0.4 0.14 250)' },
  Operador: { bg: 'oklch(0.94 0.05 175)', fg: 'oklch(0.42 0.11 175)' },
  Administrador: { bg: 'oklch(0.94 0.05 50)', fg: 'oklch(0.46 0.14 50)' },
};

export const badgeStyle = (bg, fg) => ({
  fontSize: 11,
  fontWeight: 700,
  padding: '4px 10px',
  borderRadius: 999,
  background: bg,
  color: fg,
});

export const smallBadgeStyle = (bg, fg) => ({
  fontSize: 11,
  fontWeight: 700,
  padding: '3px 9px',
  borderRadius: 999,
  background: bg,
  color: fg,
});

export const card = {
  background: 'white',
  border: `1px solid ${colors.border}`,
  borderRadius: 14,
  padding: 22,
  boxSizing: 'border-box',
};

export const statCard = {
  background: 'white',
  border: `1px solid ${colors.border}`,
  borderRadius: 12,
  padding: '18px 20px',
};

export const label = {
  fontSize: 12.5,
  fontWeight: 600,
  color: colors.textMuted2,
};

export const input = {
  width: '100%',
  padding: '12px 14px',
  borderRadius: 10,
  border: `1px solid ${colors.borderInput}`,
  fontSize: 15,
  outline: 'none',
  boxSizing: 'border-box',
};

export const inputSm = {
  width: '100%',
  padding: '11px 13px',
  borderRadius: 9,
  border: `1px solid ${colors.borderInput}`,
  fontSize: 14,
  boxSizing: 'border-box',
};

export const primaryButton = {
  padding: '13px',
  borderRadius: 10,
  border: 'none',
  background: colors.accent,
  color: 'white',
  fontSize: 14.5,
  fontWeight: 700,
  cursor: 'pointer',
};

export const darkButton = {
  padding: '13px',
  borderRadius: 10,
  border: 'none',
  background: colors.dark,
  color: 'white',
  fontSize: 14.5,
  fontWeight: 600,
  cursor: 'pointer',
};

export const ghostButton = {
  padding: '11px',
  borderRadius: 10,
  border: `1px solid ${colors.borderButton}`,
  background: 'white',
  fontSize: 13.5,
  fontWeight: 600,
  cursor: 'pointer',
  color: colors.textMuted2,
};

export const tabStyle = (active) => ({
  padding: '9px 16px',
  borderRadius: 9,
  border: `1px solid ${active ? colors.accent : colors.borderButton}`,
  background: active ? colors.accent : 'white',
  color: active ? 'white' : colors.textMuted2,
  fontSize: 13,
  fontWeight: 600,
  cursor: 'pointer',
});

export const th = {
  textAlign: 'left',
  padding: '12px 16px',
  fontSize: 11.5,
  textTransform: 'uppercase',
  letterSpacing: '0.04em',
  color: colors.textMuted,
};

export const thRight = { ...th, textAlign: 'right' };

export const td = { padding: '12px 16px' };
export const tdRight = { ...td, textAlign: 'right' };
export const tdMono = { ...td, fontFamily: 'Consolas,monospace', color: colors.textMuted };

export const tableWrap = {
  background: 'white',
  border: `1px solid ${colors.border}`,
  borderRadius: 14,
  overflow: 'hidden',
};

export const table = { width: '100%', borderCollapse: 'collapse', fontSize: 13.5 };

export const tr = { borderTop: `1px solid ${colors.borderLighter}` };
