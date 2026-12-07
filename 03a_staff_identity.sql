-- Source for a NEW dedicated SmartPermit test installation only.
-- Run under SET ROLE smartpermit_owner after 03_guards_and_audit.sql.
-- Never replay against an installed function without comparing pg_get_functiondef.
BEGIN;
DO $$
BEGIN
 IF current_database() <> 'smartpermit_sl_test'
    OR current_user <> 'smartpermit_owner' THEN
  RAISE EXCEPTION 'Unexpected database or schema-installation role';
 END IF;
 IF to_regprocedure('smartpermit.require_actor()') IS NULL
    OR to_regclass('smartpermit.staff_users') IS NULL THEN
  RAISE EXCEPTION 'Staff identity prerequisites missing';
 END IF;
 IF to_regprocedure('smartpermit.current_staff_identity()') IS NOT NULL THEN
  RAISE EXCEPTION 'Staff identity function already exists; compare installed definition first';
 END IF;
END $$;

CREATE FUNCTION smartpermit.current_staff_identity()
RETURNS TABLE(login text, display_name text, role_code text)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, smartpermit AS $$
DECLARE v_actor bigint;
BEGIN
 v_actor := smartpermit.require_actor();
 RETURN QUERY
 SELECT s.login::text, s.display_name::text, s.role_code::text
 FROM smartpermit.staff_users AS s
 WHERE s.id = v_actor AND s.db_role_name::text = session_user AND s.active;
 IF NOT FOUND THEN
  RAISE EXCEPTION 'Active staff login required';
 END IF;
END $$;
REVOKE ALL ON FUNCTION smartpermit.current_staff_identity() FROM PUBLIC;
-- 10_staff_grants.sql grants EXECUTE to the three NOLOGIN staff groups later.
COMMIT;
