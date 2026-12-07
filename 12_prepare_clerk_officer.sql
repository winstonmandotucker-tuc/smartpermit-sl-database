-- REVIEW ONLY: trusted postgres session on smartpermit_sl_test. Never execute without authorization.
-- Creates dormant NOLOGIN identities, exactly one inherited group each, and fictional mappings.
-- Later, set passwords privately and separately enable LOGIN with 13_enable_clerk_officer.sql.
BEGIN;
DO $$
BEGIN
 IF current_database()<>'smartpermit_sl_test' OR session_user<>'postgres'
    OR current_user<>session_user
    OR current_setting('server_version_num')::integer/10000<>18
    OR NOT (SELECT rolsuper FROM pg_roles WHERE rolname=session_user) THEN
  RAISE EXCEPTION 'Wrong database, administrator, or PostgreSQL major version';
 END IF;
 IF EXISTS (SELECT 1 FROM pg_roles
             WHERE rolname IN ('smartpermit_clerk_001','smartpermit_officer_001'))
    OR EXISTS (SELECT 1 FROM smartpermit.staff_users
      WHERE login IN ('smartpermit_clerk_001','smartpermit_officer_001')
         OR db_role_name::text IN ('smartpermit_clerk_001','smartpermit_officer_001')) THEN
  RAISE EXCEPTION 'Proposed staff identity already exists';
 END IF;
 IF (SELECT count(*) FROM smartpermit.staff_users)<>1
    OR NOT EXISTS (SELECT 1 FROM smartpermit.staff_users
      WHERE login='smartpermit_admin_001' AND db_role_name='smartpermit_admin_001'
        AND role_code='ADMIN' AND active)
    OR NOT EXISTS (SELECT 1 FROM pg_roles
      WHERE rolname='smartpermit_admin_001' AND rolcanlogin) THEN
  RAISE EXCEPTION 'Administrator baseline changed';
 END IF;
 IF (SELECT count(*) FROM pg_roles
     WHERE rolname IN ('smartpermit_owner','smartpermit_admin','smartpermit_clerk','smartpermit_officer')
       AND NOT rolcanlogin AND NOT rolsuper AND NOT rolcreatedb AND NOT rolcreaterole
       AND NOT rolbypassrls AND NOT rolreplication)<>4 THEN
  RAISE EXCEPTION 'Protected privilege groups or owner differ';
 END IF;
 IF NOT has_database_privilege('smartpermit_clerk','smartpermit_sl_test','CONNECT')
    OR NOT has_database_privilege('smartpermit_officer','smartpermit_sl_test','CONNECT')
    OR NOT has_schema_privilege('smartpermit_clerk','smartpermit','USAGE')
    OR NOT has_schema_privilege('smartpermit_officer','smartpermit','USAGE')
    OR NOT has_function_privilege('smartpermit_clerk',
      'smartpermit.create_application(bigint,bigint,bigint)','EXECUTE')
    OR has_function_privilege('smartpermit_officer',
      'smartpermit.create_application(bigint,bigint,bigint)','EXECUTE') THEN
  RAISE EXCEPTION 'Staff grants baseline differs';
 END IF;
END $$;
CREATE ROLE smartpermit_clerk_001 NOLOGIN INHERIT NOSUPERUSER NOCREATEDB
 NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD NULL CONNECTION LIMIT 5;
CREATE ROLE smartpermit_officer_001 NOLOGIN INHERIT NOSUPERUSER NOCREATEDB
 NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD NULL CONNECTION LIMIT 5;
GRANT smartpermit_clerk TO smartpermit_clerk_001 WITH INHERIT TRUE, SET FALSE, ADMIN FALSE;
GRANT smartpermit_officer TO smartpermit_officer_001 WITH INHERIT TRUE, SET FALSE, ADMIN FALSE;
SET ROLE smartpermit_owner;
INSERT INTO smartpermit.staff_users(login,db_role_name,display_name,role_code,active)
VALUES ('smartpermit_clerk_001','smartpermit_clerk_001','Demo Registration Clerk','CLERK',true),
       ('smartpermit_officer_001','smartpermit_officer_001','Demo Review Officer','OFFICER',true);
RESET ROLE;
COMMIT;
