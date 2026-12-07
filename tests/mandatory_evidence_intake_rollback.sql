-- SOURCE ONLY. Run separately as an individually authenticated Administrator and Clerk,
-- after authorized patch deployment. Every created row is rolled back.
\set ON_ERROR_STOP on
BEGIN;
DO $$
DECLARE v_case text; v_app bigint; v_req bigint; v_other bigint;
 v_applicant bigint; v_category bigint; v_rejected boolean;
 v_name text; v_mime text; v_bytes bigint; v_sha text; v_ref text;
 v_actual_status text; v_expected_status text;
BEGIN
 IF current_database()<>'smartpermit_sl_test' THEN RAISE EXCEPTION 'Wrong test database'; END IF;
 IF current_user<>session_user THEN
  RAISE EXCEPTION 'Test requires an individual login without SET ROLE'; END IF;
 IF NOT ((pg_has_role(session_user,'smartpermit_admin','USAGE')
          AND NOT pg_has_role(session_user,'smartpermit_clerk','USAGE'))
      OR (pg_has_role(session_user,'smartpermit_clerk','USAGE')
          AND NOT pg_has_role(session_user,'smartpermit_admin','USAGE')))
    OR pg_has_role(session_user,'smartpermit_officer','USAGE') THEN
  RAISE EXCEPTION 'Test requires exactly one inherited intake privilege group'; END IF;
 SELECT id INTO v_applicant FROM smartpermit.applicants ORDER BY id LIMIT 1;
 SELECT id INTO v_category FROM smartpermit.categories
  WHERE code='EVENT' AND active ORDER BY id LIMIT 1;
 IF v_applicant IS NULL OR v_category IS NULL THEN RAISE EXCEPTION 'Fictional seed missing'; END IF;
 FOREACH v_case IN ARRAY ARRAY['missing','filename_only','reference_only',
  'missing_mime','missing_size','missing_checksum','blank_filename',
  'blank_reference','whitespace_filename','whitespace_reference','complete'] LOOP
  v_app:=smartpermit.create_application(v_applicant,v_category);
  SELECT min(id),max(id) INTO v_req,v_other FROM smartpermit.application_requirements
   WHERE application_id=v_app AND required_snapshot;
  IF v_req IS NULL OR v_other IS NULL OR v_req=v_other THEN
   RAISE EXCEPTION 'Expected two mandatory snapshot rows'; END IF;
  -- This case is complete; only v_req varies. The other item always remains complete.
  PERFORM smartpermit.correct_evidence(v_other,'fictional-other.pdf',
   'application/pdf',1024,repeat('a',64),'classroom/fictional-other.pdf');
  v_name:='fictional-evidence.pdf'; v_mime:='application/pdf'; v_bytes:=1024;
  v_sha:=repeat('b',64); v_ref:='classroom/fictional-evidence.pdf';
  CASE v_case
   WHEN 'missing' THEN v_name:=NULL; v_mime:=NULL; v_bytes:=NULL; v_sha:=NULL; v_ref:=NULL;
   WHEN 'filename_only' THEN v_mime:=NULL; v_bytes:=NULL; v_sha:=NULL; v_ref:=NULL;
   WHEN 'reference_only' THEN v_name:=NULL; v_mime:=NULL; v_bytes:=NULL; v_sha:=NULL;
   WHEN 'missing_mime' THEN v_mime:=NULL;
   WHEN 'missing_size' THEN v_bytes:=NULL;
   WHEN 'missing_checksum' THEN v_sha:=NULL;
   WHEN 'blank_filename' THEN v_name:='';
   WHEN 'blank_reference' THEN v_ref:='';
   WHEN 'whitespace_filename' THEN v_name:='   ';
   WHEN 'whitespace_reference' THEN v_ref:='   ';
   ELSE NULL; -- 'complete' retains all five valid evidence fields.
  END CASE;
  IF v_case<>'missing' THEN
   PERFORM smartpermit.correct_evidence(v_req,v_name,v_mime,v_bytes,v_sha,v_ref);
  END IF;
  v_rejected:=false;
  BEGIN
   PERFORM smartpermit.submit_application(v_app);
  EXCEPTION WHEN OTHERS THEN
   v_rejected:=true;
   IF SQLSTATE<>'P0001' OR SQLERRM<>'Mandatory evidence missing' THEN RAISE; END IF;
  END;
  IF (v_case='complete' AND v_rejected) OR (v_case<>'complete' AND NOT v_rejected) THEN
   RAISE EXCEPTION 'Unexpected submission result for %',v_case;
  END IF;
  v_expected_status:=CASE WHEN v_case='complete' THEN 'SUBMITTED' ELSE 'DRAFT' END;
  SELECT status INTO v_actual_status FROM smartpermit.applications WHERE id=v_app;
  IF v_actual_status IS DISTINCT FROM v_expected_status THEN
   RAISE EXCEPTION 'Unexpected post-submit status for %',v_case;
  END IF;
 END LOOP;
END $$;
ROLLBACK;
-- Compare applications, requirements and audit counts before and after in a
-- separately authorized read-only owner session. All must match baseline.
