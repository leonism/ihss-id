import tailwindcss from '@tailwindcss/vite'

// Cloudflare Workers Builds must set IHSS_DEPLOY_ENV=staging for the isolated
// staging deployment. The ordinary build retains the production Worker name
// and production runtime values from wrangler.jsonc.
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
    // Both environments export and host the Durable Object inside the app Worker.
    preset: './cloudflare/ihss-preset',
    cloudflare: {
      deployConfig: true,
      nodeCompat: true,
      wrangler: {
        ...(isStagingDeployment
          ? {
              name: 'ihss-id',
              vars: {
                NUXT_PUBLIC_APP_ENV: 'staging',
                NUXT_PUBLIC_APP_URL: 'https://ihss-id.gerryleonugroho.workers.dev',
                NUXT_PUBLIC_SUPABASE_URL: 'https://wkrtnuovjgvwjctuilnh.supabase.co',
                // Supabase publishable keys are intentionally public client credentials.
                NUXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_jzur35JRwk-BssbthmES6Q_tGqxRipE',
              },
            }
          : {}),
        durable_objects: {
          bindings: [
            { name: 'IHSS_RATE_LIMIT_COUNTER', class_name: 'IHSSRateLimitCounter' },
          ],
        },
        migrations: [
          { tag: 'v1', new_sqlite_classes: ['IHSSRateLimitCounter'] },
        ],
      },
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
