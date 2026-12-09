-- ADR 0009 follow-up: preserve at least one active PLATFORM_ADMIN super-admin.
-- Protects all paths that can remove or activate super-admin eligibility:
-- flag changes, account activation/deactivation, and role transitions.
-- A transaction-scoped advisory lock serializes concurrent eligibility loss.

CREATE OR REPLACE FUNCTION private.guard_super_admin_flag()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  actor_is_super boolean;
  actor_user_id uuid;
  old_is_eligible boolean;
  new_is_eligible boolean;
  super_admin_count integer;
BEGIN
  IF NEW.is_super_admin IS TRUE
    AND NOT EXISTS (
      SELECT 1
      FROM public.roles r
      WHERE r.id = NEW.role_id
        AND r.role_name = 'PLATFORM_ADMIN'
    )
  THEN
    RAISE EXCEPTION 'SUPER_ADMIN_ROLE_REQUIRED'
      USING ERRCODE = '42501';
  END IF;

  old_is_eligible := OLD.is_super_admin
    AND OLD.is_active
    AND EXISTS (
      SELECT 1 FROM public.roles r
      WHERE r.id = OLD.role_id
        AND r.role_name = 'PLATFORM_ADMIN'
    );

  new_is_eligible := NEW.is_super_admin
    AND NEW.is_active
    AND EXISTS (
      SELECT 1 FROM public.roles r
      WHERE r.id = NEW.role_id
        AND r.role_name = 'PLATFORM_ADMIN'
    );

  -- Any grant/revocation or transition into/out of the active super-admin
  -- set requires an existing super-admin actor when the request has a JWT.
  IF NEW.is_super_admin IS DISTINCT FROM OLD.is_super_admin
    OR new_is_eligible IS DISTINCT FROM old_is_eligible
  THEN
    actor_user_id := private.current_app_user_id();
    actor_is_super := private.current_is_super_admin();

    -- Trusted migration/bootstrap service contexts have no end-user JWT.
    IF auth.uid() IS NOT NULL THEN
      IF NOT actor_is_super THEN
        RAISE EXCEPTION 'SUPER_ADMIN_REQUIRED'
          USING ERRCODE = '42501';
      END IF;

      IF old_is_eligible
        AND NOT new_is_eligible
        AND actor_user_id = OLD.id
      THEN
        RAISE EXCEPTION 'SUPER_ADMIN_SELF_REVOKE_FORBIDDEN'
          USING ERRCODE = '42501';
      END IF;
    END IF;
  END IF;

  -- Do not allow the last eligible super-admin to be demoted, deactivated,
  -- or moved away from PLATFORM_ADMIN. The advisory lock prevents two
  -- concurrent transactions from each observing the other as the survivor.
  IF old_is_eligible AND NOT new_is_eligible THEN
    PERFORM pg_catalog.pg_advisory_xact_lock(20261209091500::bigint);

    SELECT count(*)::integer
      INTO super_admin_count
      FROM public.users u
      JOIN public.roles r ON r.id = u.role_id
     WHERE u.id <> OLD.id
       AND u.is_super_admin IS TRUE
       AND u.is_active IS TRUE
       AND r.role_name = 'PLATFORM_ADMIN';

    IF super_admin_count < 1 THEN
      RAISE EXCEPTION 'LAST_SUPER_ADMIN_REQUIRED'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.guard_super_admin_flag() FROM PUBLIC;
