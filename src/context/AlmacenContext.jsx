import { createContext, useCallback, useContext, useRef, useState } from 'react';
import * as api from '../lib/api';

const AlmacenContext = createContext(null);

// Estado cruzado entre pantallas (usuario en sesion, pantalla activa y el toast),
// equivalente a lo que en dc_script.js vivia en `this.state`/`this.setState` de
// un solo componente. Cada pantalla sigue cargando sus propios datos via
// src/lib/api.js + los mappers.
export function AlmacenProvider({ children }) {
  const [currentUser, setCurrentUser] = useState(null);
  const [screen, setScreen] = useState('menu');
  const [toastMsg, setToastMsg] = useState('');
  const toastTimer = useRef(null);

  const showToast = useCallback((msg) => {
    setToastMsg(msg);
    clearTimeout(toastTimer.current);
    toastTimer.current = setTimeout(() => setToastMsg(''), 3200);
  }, []);

  const login = useCallback(async (loginId, password) => {
    const user = await api.login(loginId, password);
    setCurrentUser(user);
    setScreen(user.rol === 'Operador' ? 'salida' : 'menu');
    return user;
  }, []);

  const logout = useCallback(async () => {
    try {
      await api.logout();
    } catch (e) {
      // ignorar: de todas formas limpiamos la sesion local
    }
    setCurrentUser(null);
    setScreen('menu');
  }, []);

  const value = {
    currentUser,
    setCurrentUser,
    screen,
    setScreen,
    goMenu: () => setScreen('menu'),
    toastMsg,
    showToast,
    login,
    logout,
  };

  return <AlmacenContext.Provider value={value}>{children}</AlmacenContext.Provider>;
}

export function useAlmacen() {
  const ctx = useContext(AlmacenContext);
  if (!ctx) throw new Error('useAlmacen debe usarse dentro de <AlmacenProvider>');
  return ctx;
}
