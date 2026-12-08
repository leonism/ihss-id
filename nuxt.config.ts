import tailwindcss from '@tailwindcss/vite'

export default defineNuxtConfig({
  compatibilityDate: '2026-12-07',
  devtools: { enabled: false },
  css: ['~/assets/css/main.css'],
  vite: {
    plugins: [tailwindcss()],
  },
  typescript: {
    strict: true,
    typeCheck: false,
  },
  runtimeConfig: {
    // Private values can be supplied as NUXT_SUPABASE_SERVICE_ROLE_KEY or,
    // on Cloudflare Workers, through the request-scoped secret binding.
    supabaseServiceRoleKey: '',
    // Local Node development only; Cloudflare uses the request-scoped Worker secret.
    ihssRateLimitHmacSecret: '',
    public: {
      appEnv: 'development',
      appUrl: 'http://localhost:3000',
      supabaseUrl: '',
      supabaseAnonKey: '',
      supabasePublishableKey: '',
    },
  },
  nitro: {
    preset: 'cloudflare_module',
    cloudflare: {
      deployConfig: true,
      nodeCompat: true,
    },
    routeRules: {
      '/**': {
        headers: {
          'X-Content-Type-Options': 'nosniff',
          'X-Frame-Options': 'DENY',
          'Referrer-Policy': 'strict-origin-when-cross-origin',
          'Permissions-Policy': 'camera=(), microphone=(), geolocation=()',
        },
      },
      '/api/v1/**': {
        headers: {
          'Cache-Control': 'private, no-store, max-age=0',
          'Pragma': 'no-cache',
          'Expires': '0',
        },
      },
    },
  },
})
