-- ADR 0009: super-admin is a protected subset of PLATFORM_ADMIN.

ALTER TABLE public.users
  ADD COLUMN IF NOT EXISTS is_super_admin BOOLEAN NOT NULL DEFAULT false;

CREATE INDEX IF NOT EXISTS users_super_admin_idx
  ON public.users (id)
  WHERE is_super_admin;

CREATE OR REPLACE FUNCTION private.current_is_super_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT COALESCE((
    SELECT u.is_super_admin
    FROM public.users u
    JOIN public.roles r ON r.id = u.role_id
    WHERE u.auth_user_id = auth.uid()
      AND u.is_active
      AND r.role_name = 'PLATFORM_ADMIN'
    LIMIT 1
  ), false);
$$;

REVOKE ALL ON FUNCTION private.current_is_super_admin() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.current_is_super_admin() TO authenticated;

CREATE OR REPLACE FUNCTION private.guard_super_admin_flag()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  actor_is_super boolean;
  actor_user_id uuid;
  super_admin_count integer;
BEGIN
  IF NEW.is_super_admin IS DISTINCT FROM OLD.is_super_admin THEN
    actor_user_id := private.current_app_user_id();
    actor_is_super := private.current_is_super_admin();

    -- Allow trusted non-JWT contexts (migrations/bootstrap service SQL).
    IF auth.uid() IS NULL THEN
      NULL;
    ELSE
      IF NOT actor_is_super THEN
        RAISE EXCEPTION 'SUPER_ADMIN_REQUIRED' USING ERRCODE = '42501';
      END IF;

      IF OLD.is_super_admin = true AND NEW.is_super_admin = false AND actor_user_id = OLD.id THEN
        RAISE EXCEPTION 'SUPER_ADMIN_SELF_REVOKE_FORBIDDEN' USING ERRCODE = '42501';
      END IF;
    END IF;

    IF OLD.is_super_admin = true AND NEW.is_super_admin = false THEN
      SELECT count(*) INTO super_admin_count
      FROM public.users u
      JOIN public.roles r ON r.id = u.role_id
      WHERE u.is_super_admin = true
        AND u.is_active = true
        AND r.role_name = 'PLATFORM_ADMIN'
        AND u.id <> OLD.id;

      IF super_admin_count < 1 THEN
        RAISE EXCEPTION 'LAST_SUPER_ADMIN_REQUIRED' USING ERRCODE = '42501';
      END IF;
    END IF;

    IF NEW.is_super_admin = true THEN
      IF NOT EXISTS (
        SELECT 1 FROM public.roles r
        WHERE r.id = NEW.role_id AND r.role_name = 'PLATFORM_ADMIN'
      ) THEN
        RAISE EXCEPTION 'SUPER_ADMIN_ROLE_REQUIRED' USING ERRCODE = '42501';
      END IF;
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_super_admin_flag ON public.users;
CREATE TRIGGER trg_guard_super_admin_flag
  BEFORE UPDATE OF is_super_admin, role_id, is_active ON public.users
  FOR EACH ROW
  EXECUTE FUNCTION private.guard_super_admin_flag();

REVOKE ALL ON FUNCTION private.guard_super_admin_flag() FROM PUBLIC;
