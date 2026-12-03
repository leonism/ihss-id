# Contributing to IHSS

Thanks for your interest in contributing.

## How to Contribute

1. Fork the repository and create a branch.
2. Make focused changes with clear commit messages.
3. Update documentation when behavior or architecture changes.
4. Open a pull request describing the problem, solution, and testing.

## Development Guidelines

- Keep changes small and reviewable.
- Follow the canonical stack in `docs/TECH_STACK.md` (Nuxt.js latest, Supabase, Cloudflare).
- Do not commit secrets. Use `.env.example` for documented variables.
- Add or update tests/docs for user-facing or operational changes.

## Documentation Changes

- Keep `docs/TECH_STACK.md` as the stack source of truth.
- When changing requirements or architecture, update related docs (BRD/PRD/ERD/UX/DESIGN/MIGRATION/UAT) for consistency.
- Prefer clear Bahasa Indonesia labels where the product UI specifies them, and explain them in English when needed.

## Reporting Issues

Use GitHub Issues with:

- expected behavior
- actual behavior
- reproduction steps
- screenshots/logs (redact secrets)
