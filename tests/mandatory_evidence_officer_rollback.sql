-- SOURCE ONLY. Run after authorized patch deployment as an individual Officer login.
\set ON_ERROR_STOP on
BEGIN;
DO $$
DECLARE v_applicant bigint; v_category bigint; v_denied boolean:=false;
BEGIN
 IF current_database()<>'smartpermit_sl_test' THEN RAISE EXCEPTION 'Wrong test database'; END IF;
 IF current_user<>session_user THEN
  RAISE EXCEPTION 'Test requires an individual login without SET ROLE'; END IF;
 IF NOT pg_has_role(session_user,'smartpermit_officer','USAGE')
    OR pg_has_role(session_user,'smartpermit_admin','USAGE')
    OR pg_has_role(session_user,'smartpermit_clerk','USAGE') THEN
  RAISE EXCEPTION 'Test requires only inherited Officer privileges'; END IF;
 SELECT id INTO v_applicant FROM smartpermit.applicants ORDER BY id LIMIT 1;
 SELECT id INTO v_category FROM smartpermit.categories WHERE code='EVENT' AND active LIMIT 1;
 BEGIN
  PERFORM smartpermit.create_application(v_applicant,v_category);
 EXCEPTION WHEN insufficient_privilege THEN v_denied:=true;
 END;
 IF NOT v_denied THEN RAISE EXCEPTION 'Officer intake was not denied by GRANT'; END IF;
END $$;
ROLLBACK;
