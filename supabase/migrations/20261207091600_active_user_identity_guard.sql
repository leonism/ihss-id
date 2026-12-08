-- ADR 0005 security hardening: an inactive app profile must not resolve
-- to an authorization identity, even while an unexpired Auth JWT exists.
--
-- Gate the central identity accessors so every policy that derives privileges
-- from current_role_name/current_app_user_id inherits the active-user check.

CREATE OR REPLACE FUNCTION private.current_app_user_id()
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT u.id
  FROM public.users u
  WHERE u.auth_user_id = auth.uid()
    AND u.is_active
  LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION private.current_role_name()
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT r.role_name
  FROM public.users u
  JOIN public.roles r ON r.id = u.role_id
  WHERE u.auth_user_id = auth.uid()
    AND u.is_active
  LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION private.current_facility_id()
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT u.facility_id
  FROM public.users u
  WHERE u.auth_user_id = auth.uid()
    AND u.is_active
  LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION private.current_region_id()
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT u.region_id
  FROM public.users u
  WHERE u.auth_user_id = auth.uid()
    AND u.is_active
  LIMIT 1;
$$;
