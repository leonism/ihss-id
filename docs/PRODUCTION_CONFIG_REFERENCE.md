# Production Config Reference

## Public runtime configuration

- `NUXT_PUBLIC_APP_URL`: canonical browser origin, including scheme and optional port.
- `NUXT_PUBLIC_APP_ENV`: `development`, `staging`, or `production`.
- `NUXT_PUBLIC_SUPABASE_URL`: Supabase project URL.
- `NUXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`: preferred public key; `NUXT_PUBLIC_SUPABASE_ANON_KEY` remains supported for compatibility.

Only public Supabase URL and publishable/anon keys may be exposed to browser code.

## Server-only secrets

- `NUXT_SUPABASE_SERVICE_ROLE_KEY`: server-only runtime-config option for Node-compatible hosting.
- `NUXT_IHSS_RATE_LIMIT_HMAC_SECRET`: private runtime-config secret for local Node development only (minimum 32 random characters); it is ignored outside `development` and never substitutes for the request-scoped Cloudflare Worker secret.
- `SUPABASE_SECRET_KEY` or `SUPABASE_SERVICE_ROLE_KEY`: Cloudflare Worker secret binding exposed through the request-scoped Worker environment.
- `SUPABASE_DB_URL`: operations/migration use only; never a runtime client secret.

Never prefix a service-role/secret key with `NUXT_PUBLIC_`. Never put it in a browser bundle, API response, client-readable cookie, or application log.

## Cloudflare runtime bindings

The application code reads Worker bindings from request-scoped Nitro Cloudflare context. It does not rely on Node `process.env` at request time.

Required production bindings:

| Binding | Type | Purpose |
|---|---|---|
| `SUPABASE_SECRET_KEY` | Worker secret | Server-only Supabase Admin API operations |
| `IHSS_RATE_LIMIT_COUNTER` | SQLite Durable Object binding inside the application Worker | Shared authentication and recovery rate limits |
| `IHSS_RATE_LIMIT_HMAC_SECRET` | Worker secret, minimum 32 random characters | Request-scoped HMAC-SHA256 key for rate-limit key pseudonymization and anonymous login-failure audit identifier fingerprints (never logged; no raw identifier fallback) |

The Durable Object class is implemented in `cloudflare/rate-limiter/src/index.ts` and exported by the application Worker entry through `cloudflare/ihss-preset/entry.ts`. Each environment has its own SQLite namespace inside its application Worker. No separate rate-limiter Worker or service binding is required.

**Deployment blocker:** the application Worker must be deployed with the `IHSS_RATE_LIMIT_COUNTER` binding and its Durable Object migration, and the `IHSS_RATE_LIMIT_HMAC_SECRET` secret must be present. Protected authentication requests fail closed with `503 DEPENDENCY_UNAVAILABLE` when either is unavailable. Do not remove fail-closed behavior to make local or staging tests pass.

## Supabase SSR cookies

The app uses `@supabase/ssr` with request-scoped `getAll` / `setAll` cookie handling. Supabase owns access/refresh token storage and rotation in its cookie family, normally `sb-<project-ref>-auth-token` plus chunks when necessary. The CSRF cookie is separate:

- `ihss_csrf`: readable by the browser, SameSite=Lax, Path=/.
- Supabase session cookie family: server-managed, HttpOnly, SameSite=Lax, Secure in production, Path=/.

Do not configure artificial short refresh-cookie expiries.

## Storage (canonical bucket names)

- `evidence`, `pm-proofs`, `handover-docs`, `qr-codes`, `training-docs`, `service-reports`, `distribution-receipts`, `uji-fungsi-docs`.

## Security and operations

- Missing required production Supabase configuration fails closed in the request environment check.
- Missing rate-limit Durable Object binding fails closed for protected auth request paths.
- All unsafe API requests require a valid Origin matching `NUXT_PUBLIC_APP_URL`. Login and recovery token checks may be exempt from CSRF-token equality but never from Origin validation.
- Regular logout uses Supabase `local` scope; password change uses `others`; password recovery uses `global`.
- Super-admin access requires AAL2. First-login users are restricted to the password-change flow.
- The bootstrap script is offline/manual. It is never invoked by app startup, CI, or production deployment workflows.
- No remote Supabase configuration, Auth, Storage, database, or application deployment was changed as part of repository remediation.

## Supabase invitation email configuration (owner action)

The application sends invitations through Supabase Auth Admin and redirects to the application callback. Before production invitations can work, the authorized project owner must verify the exact application callback URL in the Supabase Auth redirect URL allowlist and configure the Invite email template.

**Preferred template:** send the one-time token hash to the application callback instead of redirecting with session tokens in the URL fragment. When using the `redirectTo` value supplied by the app (it already includes the callback path and first-login destination), the invitation template link can be:

```html
<a href="{{ .RedirectTo }}&token_hash={{ .TokenHash }}&type=invite">Accept invitation</a>
```

The callback supports the default confirmation-template fragment flow as a compatibility fallback, strips the fragment before making a same-origin request, and sends the proof to the server for cookie-backed session establishment. Do not add access tokens or refresh tokens to an email template, query string, API response, log or analytics event.

The email template and redirect allowlist are hosted Supabase configuration, not repository settings. They have **not** been changed by Phase 4A-04 repository work. Validate the template with an approved staging identity before sending any production invitation. See [Supabase invitation docs](https://supabase.com/docs/guides/auth/users) and [email template docs](https://supabase.com/docs/guides/auth/auth-email-templates).

## Phase 5 operational references

- Controlled deployment preconditions and rollback: [`DEPLOYMENT_RUNBOOK.md`](DEPLOYMENT_RUNBOOK.md).
- Backup/recovery approvals, evidence and isolated restore: [`BACKUP_RESTORE_RUNBOOK.md`](BACKUP_RESTORE_RUNBOOK.md) and [`REMOTE_BACKUP_RESTORE_PLAN.md`](REMOTE_BACKUP_RESTORE_PLAN.md).
- Phase 5 execution and release gates: [`PHASE_5_IMPLEMENTATION_PLAN.md`](PHASE_5_IMPLEMENTATION_PLAN.md).
- Incident escalation and operational response: [`INCIDENT_RESPONSE_RUNBOOK.md`](INCIDENT_RESPONSE_RUNBOOK.md).
- Security assurance and dependency finding treatment: [`PHASE_5_SECURITY_ASSURANCE.md`](PHASE_5_SECURITY_ASSURANCE.md) and [`DEPENDENCY_SECURITY.md`](DEPENDENCY_SECURITY.md).
- Performance/resilience test plan: [`PERFORMANCE_AND_RESILIENCE_PLAN.md`](PERFORMANCE_AND_RESILIENCE_PLAN.md).
- UAT and controlled pilot approval: [`PHASE_5_UAT_PILOT_PLAN.md`](PHASE_5_UAT_PILOT_PLAN.md).
