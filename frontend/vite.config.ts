import { defineConfig, loadEnv } from 'vite'
import react from '@vitejs/plugin-react'

export default defineConfig(({ mode }) => {
  const { VITE_API_URL } = loadEnv(mode, process.cwd())
  const api = new URL(VITE_API_URL || 'http://localhost:8080/api')
  if (!['http:', 'https:'].includes(api.protocol) || api.search || api.hash || api.username || api.password) {
    throw new Error('VITE_API_URL musi być adresem HTTP(S) bez parametrów i danych logowania.')
  }

  return {
    plugins: [react()],
    build: {
      rolldownOptions: {
        output: {
          codeSplitting: {
            groups: [
              { name: 'react', test: /node_modules[\\/](react|react-dom|scheduler)[\\/]/ },
              { name: 'material', test: /node_modules[\\/]@(mui|emotion)[\\/]/ },
            ],
          },
        },
      },
    },
    server: {
      port: 5173,
      strictPort: true,
      proxy: {
        '^/api/': {
          target: api.origin,
          changeOrigin: true,
          rewrite: path => api.pathname.replace(/\/+$/, '') + path.slice('/api'.length),
        },
      },
    },
  }
})
