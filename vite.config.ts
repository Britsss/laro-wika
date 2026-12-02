import { defineConfig, loadEnv } from 'vite';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('.', import.meta.url));
const project = 'wsyzvaukhyclkjtyjezr';
function publicClientKey(key: string) {
  if (!key || key === 'YOUR_PUBLISHABLE_KEY' || /^sb_publishable_[\w-]+$/.test(key)) return true;
  try {
    const claims = JSON.parse(Buffer.from(key.split('.')[1], 'base64url').toString('utf8'));
    return key.split('.').length === 3 && claims.role === 'anon' && claims.ref === project;
  } catch { return false; }
}

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, root, 'VITE_');
  const key = env.VITE_SUPABASE_PUBLISHABLE_KEY || '';
  if (!publicClientKey(key)) throw new Error('Teacher portal requires a public Supabase client key.');
  const url = (env.VITE_SUPABASE_URL || '').replace(/\/$/, '');
  if (key && key !== 'YOUR_PUBLISHABLE_KEY' && url !== `https://${project}.supabase.co`)
    throw new Error('Teacher portal requires the configured project HTTPS URL.');
  return {
    root: 'apps/teacher-web',
    envDir: '../..',
    envPrefix: [],
    define: {
      'import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY': JSON.stringify(key),
      'import.meta.env.VITE_SUPABASE_URL': JSON.stringify(url),
      'import.meta.env.VITE_FIXTURE_MODE': JSON.stringify(env.VITE_FIXTURE_MODE === 'true' ? 'true' : 'false'),
    },
    build: { outDir: '../../dist/teacher-web', emptyOutDir: true },
    optimizeDeps: { include: ['pdf-lib'] },
    server: { strictPort: true, fs: { allow: [
      root + 'apps/teacher-web', root + 'node_modules', root + 'supabase/functions/_shared/contracts.ts',
    ] } },
    preview: { host: '127.0.0.1', port: 4180, strictPort: true },
  };
});
