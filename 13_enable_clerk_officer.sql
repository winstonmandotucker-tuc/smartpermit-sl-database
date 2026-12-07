-- REVIEW ONLY: run after private interactive \password for BOTH dormant roles.
-- Never enable one role if the other role or its membership/mapping fails verification.
BEGIN;
DO $$
DECLARE v_role text; v_group text; v_code text; v_entry record;
BEGIN
 IF current_database()<>'smartpermit_sl_test' OR session_user<>'postgres'
    OR current_user<>session_user
    OR current_setting('server_version_num')::integer/10000<>18
    OR NOT (SELECT rolsuper FROM pg_roles WHERE rolname=session_user) THEN
  RAISE EXCEPTION 'Wrong database or trusted administrator'; END IF;
 IF (SELECT count(*) FROM smartpermit.staff_users)<>3
    OR NOT EXISTS (SELECT 1 FROM smartpermit.staff_users
      WHERE login='smartpermit_admin_001' AND db_role_name='smartpermit_admin_001'
       AND role_code='ADMIN' AND active) THEN
  RAISE EXCEPTION 'Unexpected staff inventory'; END IF;
 FOR v_entry IN SELECT * FROM (VALUES
   ('smartpermit_clerk_001','smartpermit_clerk','CLERK'),
   ('smartpermit_officer_001','smartpermit_officer','OFFICER')) AS x(role_name,group_name,code) LOOP
  v_role:=v_entry.role_name; v_group:=v_entry.group_name; v_code:=v_entry.code;
  -- pg_roles masks passwords; check only password format in pg_authid.
  IF NOT EXISTS (SELECT 1 FROM pg_authid
    WHERE rolname=v_role AND NOT rolcanlogin AND rolpassword LIKE 'SCRAM-SHA-256$%'
      AND NOT rolsuper AND NOT rolcreatedb AND NOT rolcreaterole
      AND NOT rolbypassrls AND NOT rolreplication) THEN
   RAISE EXCEPTION 'Dormant role or SCRAM password missing: %',v_role; END IF;
  IF NOT EXISTS (SELECT 1 FROM smartpermit.staff_users
     WHERE login=v_role AND db_role_name::text=v_role AND role_code=v_code AND active)
     OR (SELECT count(*) FROM pg_auth_members WHERE member=v_role::regrole)<>1
     OR NOT EXISTS (SELECT 1 FROM pg_auth_members
       WHERE member=v_role::regrole AND roleid=v_group::regrole
        AND inherit_option AND NOT set_option AND NOT admin_option) THEN
   RAISE EXCEPTION 'Identity mapping or exclusive membership differs: %',v_role; END IF;
 END LOOP;
END $$;
ALTER ROLE smartpermit_clerk_001 LOGIN;
ALTER ROLE smartpermit_officer_001 LOGIN;
COMMIT;
