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
    // Explicitly select the root server entry so the named Durable Object
    // export is included in the deployed Cloudflare Worker module.
    serverEntry: './server.ts',
    preset: 'cloudflare_module',
    cloudflare: {
      deployConfig: true,
      nodeCompat: true,
      // Keep the service binding in one source of truth. Nitro concatenates
      // arrays while merging cloudflare.wrangler with the root Wrangler file,
      // so declaring services in both places duplicates the production binding
      // in staging output. The root Wrangler config intentionally has no services.
      wrangler: {
        ...(isStagingDeployment
          ? {
              name: 'ihss-id-staging',
              vars: {
                NUXT_PUBLIC_APP_ENV: 'staging',
                NUXT_PUBLIC_APP_URL: 'https://ihss-id-staging.gerryleonugroho.workers.dev',
                NUXT_PUBLIC_SUPABASE_URL: 'https://wkrtnuovjgvwjctuilnh.supabase.co',
                // Supabase publishable keys are intentionally public client credentials.
                NUXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_jzur35JRwk-BssbthmES6Q_tGqxRipE',
              },
              // Keep staging rate limiting inside the app Worker. The class
              // uses a dedicated SQLite Durable Object namespace, avoiding a
              // second Worker and service binding. v1/v2 preserve the earlier
              // accidental namespace lifecycle; v3 creates the active class.
              durable_objects: {
                bindings: [
                  { name: 'IHSS_RATE_LIMIT_COUNTER', class_name: 'IHSSRateLimitCounter' },
                ],
              },
              migrations: [
                { tag: 'v1', new_sqlite_classes: ['RateLimitCounter'] },
                { tag: 'v2', deleted_classes: ['RateLimitCounter'] },
                { tag: 'v3', new_sqlite_classes: ['IHSSRateLimitCounter'] },
              ],
            }
          : {}),
        ...(!isStagingDeployment
          ? {
              services: [
                {
                  binding: 'IHSS_RATE_LIMITER',
                  service: 'ihss-rate-limiter',
                },
              ],
            }
          : {}),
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
