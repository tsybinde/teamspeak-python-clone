import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import react from '@vitejs/plugin-react';
import { defineConfig, loadEnv } from 'vite';

const rootDir = path.dirname(fileURLToPath(import.meta.url));
const certsDir = path.resolve(rootDir, '..', 'certs');

function devHttps(): { cert: Buffer; key: Buffer } | undefined {
  const certPath = path.join(certsDir, 'dev-cert.pem');
  const keyPath = path.join(certsDir, 'dev-key.pem');
  if (!fs.existsSync(certPath) || !fs.existsSync(keyPath)) {
    return undefined;
  }
  return { cert: fs.readFileSync(certPath), key: fs.readFileSync(keyPath) };
}

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, rootDir, '');
  const apiTarget = env.VITE_DEV_PROXY_API ?? 'http://localhost:8000';
  const wsTarget = env.VITE_DEV_PROXY_WS ?? 'ws://localhost:8000';
  const useHttps = env.VITE_DEV_HTTPS === 'true';
  const https = useHttps ? devHttps() : undefined;

  return {
    plugins: [react()],
    resolve: {
      alias: {
        '@': path.resolve(rootDir, 'src'),
      },
    },
    server: {
      host: true,
      port: 5173,
      strictPort: true,
      https,
      proxy: {
        '/api': {
          target: apiTarget,
          changeOrigin: true,
        },
        '/ws': {
          target: wsTarget,
          changeOrigin: true,
          ws: true,
        },
      },
    },
    preview: {
      port: 4173,
    },
    build: {
      outDir: 'dist',
      sourcemap: false,
      target: 'es2022',
    },
    test: {
      environment: 'jsdom',
      globals: true,
      setupFiles: ['./tests/unit/setup.ts'],
      include: ['tests/unit/**/*.test.{ts,tsx}', 'src/**/*.test.{ts,tsx}'],
      css: false,
      restoreMocks: true,
    },
  };
});
