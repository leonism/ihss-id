# IHSS - Indonesia Health Systems Strengthening

Open-source documentation and planning baseline for the IHSS platform: a medical equipment lifecycle and service utilization management system for public health facilities.

## Target Stack

- **Frontend**: Nuxt.js (latest, Vue 3, Nitro), Tailwind CSS v4, shadcn-vue, @nuxtjs/i18n, @nuxtjs/color-mode
- **Backend/Platform**: Supabase (PostgreSQL, Auth, built-in Email, Storage, Realtime)
- **Deployment**: Cloudflare Workers/Pages, Cloudflare Queues/Cron Triggers
- **Tooling**: GitHub Actions, Sentry, Cloudflare Observability

See [`docs/TECH_STACK.md`](docs/TECH_STACK.md) for the distilled stack and decisions.

## Key Platform Capabilities

- **RBAC (Role-Based Access Control)**: role-scoped access enforced at application middleware and Supabase PostgreSQL RLS layers.
- **Audit Log**: immutable, insert-only activity trail for critical data mutations (who, when, action, entity, before/after), with restricted read access and compliance retention.
- **Bilingual UI**: Bahasa Indonesia (default) and English, with persisted language preference.
- **Dark Mode**: light default, optional dark theme, respects system preference and persists user choice.

## Repository Contents

- `docs/` - BRD, PRD, ERD, design system, UX, migration, UAT, user journey, and tech stack docs.

## Getting Started

This repository currently contains documentation. When application code is added, use:

```bash
# install
npm install

# configure environment
cp .env.example .env

# run dev
npm run dev
```

## Documentation

- [Tech Stack](docs/TECH_STACK.md)
- [Business Requirements](docs/BRD.md)
- [Product Requirements](docs/PRD.md)
- [ERD](docs/ERD.md)
- [Design System](docs/DESIGN.md)
- [UX Design System](docs/UXDS.md)
- [Migration & Seeding](docs/MIGRATION.md)
- [UAT Plan](docs/UAT.md)

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## Security

See [SECURITY.md](SECURITY.md).

## License

See [LICENSE](LICENSE).
