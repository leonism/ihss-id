# Supabase Baseline

This directory contains baseline migration drafts generated from docs (ERD/PRD/MIGRATION/ADRs). **Validate before production.**

## Order
- `migrations/20260403000100_*.sql` ... `20260403002300_*.sql` - timestamped baseline
- Apply with Supabase CLI on a clean dev/staging project: `supabase db push` / project workflow

## Validate
- RLS policies against ADR 0005 (JWT/auth.uid(), no client-set app.* vars)
- Audit log immutability: `SELECT grantee, privilege_type FROM information_schema.role_table_grants WHERE table_name='audit_log';`
- Storage buckets private + signed URL flow
- Enum/status transitions match PRD D.4/D.5
- All FR acceptance criteria mapped in PRD E.1 / UAT

## Not production-complete
- Write policies for all role-scoped tables need full PRD RBAC review
- Storage policies are draft only
- Seed data and provisioning flows need environment-specific validation
