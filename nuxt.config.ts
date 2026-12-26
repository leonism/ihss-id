import tailwindcss from '@tailwindcss/vite'

// Cloudflare Workers Builds must set IHSS_DEPLOY_ENV=staging for this isolated
// deployment. Ordinary builds retain the repository's production Wrangler
// configuration, so a staging build cannot accidentally target the production
// Worker name or publish production runtime values.
const isStagingDeployment = process.env.IHSS_DEPLOY_ENV === 'staging'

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
      ...(isStagingDeployment
        ? {
            // Nitro merges this with the root Wrangler config. These staging
            // values override the production defaults only for staging builds.
            wrangler: {
              name: 'ihss-id-staging',
              vars: {
                NUXT_PUBLIC_APP_ENV: 'staging',
                NUXT_PUBLIC_APP_URL: 'https://ihss-id-staging.gerryleonugroho.workers.dev',
                NUXT_PUBLIC_SUPABASE_URL: 'https://wkrtnuovjgvwjctuilnh.supabase.co',
              },
              services: [
                {
                  binding: 'IHSS_RATE_LIMITER',
                  service: 'ihss-rate-limiter-staging',
                },
              ],
            },
          }
        : {}),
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
