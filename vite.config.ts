import tailwindcss from '@tailwindcss/vite';
import react from '@vitejs/plugin-react';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { defineConfig, loadEnv } from 'vite';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), '');

  // Option A Vercel Non-VITE_ Allowlist Bridge:
  // Strictly maps ONLY the 7 allowlisted client-safe public keys; all server-only secrets stay excluded.
  const supabaseUrl =
    env.VITE_SUPABASE_URL ||
    env.SUPABASE_URL ||
    'https://tcflglijmtegujkuzcyn.supabase.co';
  const supabaseAnonKey =
    env.VITE_SUPABASE_ANON_KEY ||
    env.SUPABASE_ANON_KEY ||
    'sb_publishable_2-0RY7aHtubt70tNha0auQ_QJdi_Bur';
  const livekitUrl =
    env.VITE_LIVEKIT_URL ||
    env.LIVEKIT_URL ||
    'wss://act-like-it-3nsihhbg.livekit.cloud';
  const geminiApiKey = env.VITE_GEMINI_API_KEY || env.GEMINI_API_KEY || '';
  const geminiApiKeyBackup =
    env.VITE_GEMINI_API_KEY_BACKUP || env.GEMINI_API_KEY_BACKUP || '';
  const groqApiKey = env.VITE_GROQ_API_KEY || env.GROQ_API_KEY || '';
  const openRouterApiKey =
    env.VITE_OPENROUTER_API_KEY || env.OPENROUTER_API_KEY || '';

  return {
    plugins: [react(), tailwindcss()],
    define: {
      'import.meta.env.VITE_SUPABASE_URL': JSON.stringify(supabaseUrl),
      'import.meta.env.VITE_SUPABASE_ANON_KEY': JSON.stringify(supabaseAnonKey),
      'import.meta.env.VITE_LIVEKIT_URL': JSON.stringify(livekitUrl),
      'import.meta.env.VITE_GEMINI_API_KEY': JSON.stringify(geminiApiKey),
      'import.meta.env.VITE_GEMINI_API_KEY_BACKUP':
        JSON.stringify(geminiApiKeyBackup),
      'import.meta.env.VITE_GROQ_API_KEY': JSON.stringify(groqApiKey),
      'import.meta.env.VITE_OPENROUTER_API_KEY':
        JSON.stringify(openRouterApiKey),
    },
    resolve: {
      alias: {
        '@': path.resolve(__dirname, '.'),
      },
    },
    server: {
      port: 3000,
      host: '0.0.0.0',
      allowedHosts: true as const,
      // HMR is disabled in AI Studio via DISABLE_HMR env var.
      // Do not modify—file watching is disabled to prevent flickering during agent edits.
      hmr: process.env.DISABLE_HMR !== 'true',
      // Disable file watching when DISABLE_HMR is true to save CPU during agent edits.
      watch: process.env.DISABLE_HMR === 'true' ? null : {},
    },
    build: {
      sourcemap: false,
      minify: 'terser' as const,
      terserOptions: {
        compress: {
          drop_console: true,
          drop_debugger: true,
        },
      },
    },
  };
});
