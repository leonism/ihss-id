-- DRAFT: Supabase Storage bucket policies. Validate bucket names and RBAC before applying.
-- Buckets: evidence, pm-proofs, handover-docs, qr-codes (private)

-- Example: authenticated users can read objects in allowed buckets via signed URLs/server-mediated access.
-- Adjust policies to match PRD/ERD scope. Prefer server-issued signed URLs for downloads/uploads.

-- insert into storage.buckets (id, name, public) values
-- ('evidence','evidence',false),('pm-proofs','pm-proofs',false),
-- ('handover-docs','handover-docs',false),('qr-codes','qr-codes',false)
-- on conflict (id) do nothing;

-- CREATE POLICY "authenticated read evidence" ON storage.objects
-- FOR SELECT TO authenticated
-- USING (bucket_id = 'evidence' AND public.current_role_name() IN ('PLATFORM_ADMIN','FACILITY_ADMIN','FIELD_ENGINEER','DINAS_KESEHATAN','KEMENKES'));
