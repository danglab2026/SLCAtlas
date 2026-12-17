import { fileURLToPath, URL } from 'node:url'
import { defineConfig } from 'vitest/config'
import Vue from '@vitejs/plugin-vue'
import Vuetify, { transformAssetUrls } from 'vite-plugin-vuetify'
import AutoImport from 'unplugin-auto-import/vite'
import Components from 'unplugin-vue-components/vite'
import VueRouter from 'unplugin-vue-router/vite'
import Layouts from 'vite-plugin-vue-meta-layouts'
import { VueRouterAutoImports } from 'unplugin-vue-router'
import regexpPlugin from 'rollup-plugin-regexp'
import * as mdicons from '@mdi/js'
import { loadEnv } from 'vite'

const mdi: Record<string, string> = {}
Object.keys(mdicons).forEach((key) => {
  const value = (mdicons as Record<string, string>)[key]
  mdi[
    key
      .replace(/([A-Z])/g, '-$1')
      .toLowerCase()
      .replace(/([0-9]+)/g, '-$1')
  ] = value
})

// https://vitejs.dev/config/
export default defineConfig(({ mode }) => {
  // Type declaration generators start file watchers, which are useful during
  // development but unnecessary for a production build and can exceed the
  // low per-process descriptor limit on some macOS environments.
  const generateTypes = mode !== 'production'
  return {
    plugins: [
      regexpPlugin({
        exclude: ['node_modules/**'],
        find: /\b(?<![/\w])(mdi-[\w-]+)\b(?!\.)/,
        replace: (match: string) => {
          if (mdi[match]) {
            return mdi[match]
          } else {
            return match
          }
        },
        sourcemap: false,
      }),
      VueRouter({
        importMode: 'sync',
        watch: mode !== 'production' && !process.env.CI,
        dts: generateTypes ? './src/typed-router.d.ts' : false,
      }),
      Vue({
        template: { transformAssetUrls },
        features: { propsDestructure: true },
      }),
      Layouts(),
      Vuetify({ autoImport: true }),
      Components({ dts: generateTypes ? './src/components.d.ts' : false, types: [] }),
      AutoImport({
        imports: [
          'vue',
          'pinia',
          VueRouterAutoImports,
          {
            vuetify: [
              'useTheme',
              'useRtl',
              'useLocale',
              'useDisplay',
              'useLayout',
            ],
          },
        ],
        dts: generateTypes ? 'src/auto-imports.d.ts' : false,
        dirs: ['src/stores'],
      }),
    ],

    /** ✅ 这里是你要加的 proxy */
    server: {
      proxy: {
        '/api': {
          target: loadEnv(mode, process.cwd(), "").VITE_APP_API_TARGET || 'http://127.0.0.1:8000',
          changeOrigin: true,
          secure: false,
          rewrite: (path) => path.replace(/^\/api/, ''),
        },
      },
    },

    css: {
      devSourcemap: true,
    },

    resolve: {
      alias: {
        '@': fileURLToPath(new URL('./src', import.meta.url)),
      },
    },

    test: {
      globals: true,
      include: ['test/**/*.{test,spec}.ts', 'src/**/__tests__/*'],
      environment: 'jsdom',
      setupFiles: ['./test/setup.ts'],
      server: { deps: { inline: ['vuetify'] } },
    },
  }
})
