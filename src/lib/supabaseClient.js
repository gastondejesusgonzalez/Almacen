import { createClient } from '@supabase/supabase-js';

const rawUrl = import.meta.env.VITE_SUPABASE_URL;
const anonKey = import.meta.env.VITE_SUPABASE_ANON_KEY;

if (!rawUrl || !anonKey) {
  throw new Error(
    'Faltan VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY. Definelas en tu archivo .env (ver .env.example).'
  );
}

// El cliente de supabase-js espera la URL base del proyecto (https://xxx.supabase.co),
// no el endpoint /rest/v1/ — se quita por si se pego con ese sufijo.
const url = rawUrl.replace(/\/rest\/v1\/?$/, '');

export const supabase = createClient(url, anonKey, {
  auth: { persistSession: false },
});
