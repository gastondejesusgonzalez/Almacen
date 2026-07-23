import { useEffect, useState } from 'react';
import { AlmacenProvider, useAlmacen } from './context/AlmacenContext';
import * as api from './lib/api';
import LoginScreen from './components/LoginScreen';
import AppShell from './components/AppShell';

function AppInner() {
  const { currentUser, setCurrentUser, setScreen } = useAlmacen();
  const [checking, setChecking] = useState(true);

  useEffect(() => {
    let cancelled = false;
    (async () => {
      try {
        const user = await api.sessionCheck();
        if (!cancelled && user) {
          setCurrentUser(user);
          setScreen(user.rol === 'Operador' ? 'salida' : 'menu');
        }
      } catch (e) {
        // Sin backend disponible o sesion invalida: simplemente mostramos el login.
      } finally {
        if (!cancelled) setChecking(false);
      }
    })();
    return () => {
      cancelled = true;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  if (checking) {
    return <div style={{ minHeight: '100vh', background: 'oklch(0.97 0.006 250)' }} />;
  }

  return currentUser ? <AppShell /> : <LoginScreen />;
}

export default function App() {
  return (
    <AlmacenProvider>
      <AppInner />
    </AlmacenProvider>
  );
}
