# Sistema de Almacén

App de control de almacén (entradas, salidas, autodespacho, inventario, reportes) para una clínica dental. React + Vite en el frontend, Supabase (Postgres) como base de datos y autenticación.

## 1. Configurar Supabase

1. Abre tu proyecto de Supabase → **SQL Editor**.
2. Pega el contenido completo de [`supabase/schema.sql`](./supabase/schema.sql) y ejecútalo (una sola vez). Esto crea:
   - Las tablas del sistema (`usuarios`, `productos`, `movimientos`, `proveedores`, `categorias`, `unidades`, `catalogo_log`, `clinica_config`, `sesiones`).
   - Un modelo de autenticación propio (sin Supabase Auth): las contraseñas se guardan con hash bcrypt (`pgcrypto`) y cada login genera un token de sesión guardado en la tabla `sesiones`.
   - Funciones `rpc_*` que son el único punto de acceso a los datos — todas las tablas tienen Row Level Security activado sin políticas, así que `anon`/`authenticated` no pueden leer ni escribir las tablas directamente, solo pueden ejecutar las funciones `rpc_*` (equivalente al `require_login()`/`require_role()` del backend original).
   - Datos de ejemplo: ~100 productos dentales, proveedores, categorías/unidades, y movimientos históricos de muestra.
3. El script crea estos usuarios de prueba (usuario / contraseña):

   | Usuario | Contraseña | Rol |
   |---|---|---|
   | carlos | 12345 | Almacenista |
   | luis | 12345 | Administrador |
   | ana, pedro, sofia, jorge, miriam | 12345 | Operador |
   | lalo | 123 | Almacenista |
   | gaston | 123 | Operador |

   Cámbialas antes de usar esto en producción real (puedes editar el usuario desde la pantalla de **Usuarios** una vez dentro, con una cuenta Administrador).

## 2. Configurar variables de entorno

```
cp .env.example .env
```

Edita `.env` con los datos de tu proyecto (Supabase → Project Settings → API):

```
VITE_SUPABASE_URL=https://TU-PROYECTO.supabase.co
VITE_SUPABASE_ANON_KEY=tu-anon-key
```

`VITE_SUPABASE_URL` es la URL base del proyecto (no el endpoint `/rest/v1/`; si la pegas con ese sufijo, el cliente lo recorta automáticamente).

## 3. Correr en local

```
npm install
npm run dev
```

## 4. Desplegar en Netlify

1. En Netlify: **Add new site → Import an existing project**, y conecta este repositorio de GitHub.
2. Configuración de build:
   - **Build command:** `npm run build`
   - **Publish directory:** `dist`
   (Netlify debería detectar esto solo desde `netlify.toml`, pero verifícalo en *Site settings → Build & deploy*.)
3. En **Site settings → Environment variables**, agrega manualmente:
   - `VITE_SUPABASE_URL` = `https://TU-PROYECTO.supabase.co`
   - `VITE_SUPABASE_ANON_KEY` = tu anon/public key de Supabase
4. Volver a desplegar (Deploys → Trigger deploy) para que Netlify use las nuevas variables.

## Estructura

```
supabase/schema.sql   Esquema completo de la base de datos + funciones RPC + datos de ejemplo
src/lib/supabaseClient.js   Cliente de Supabase (lee las variables de entorno VITE_*)
src/lib/api.js        Todas las llamadas al backend (una función por cada rpc_*)
src/lib/mappers.js     Convierte las filas de la base de datos a la forma que usa la UI
src/components/       Pantallas y componentes de la interfaz
```
