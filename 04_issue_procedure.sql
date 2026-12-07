-- Owner-only procedure. No EXECUTE granted to a shared application login.
BEGIN;
CREATE PROCEDURE smartpermit.issue_authorization(p_application_id bigint)
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_app smartpermit.applications%ROWTYPE; v_decision text;
        v_role text; v_prefix text; v_number text; v_issued timestamptz;
        p_actor_id bigint;
BEGIN
 p_actor_id:=smartpermit.require_actor();
 SELECT role_code INTO v_role FROM smartpermit.staff_users
 WHERE id=p_actor_id AND active;
 IF v_role NOT IN ('OFFICER','ADMIN') THEN RAISE EXCEPTION 'Officer role required'; END IF;
 SELECT * INTO v_app FROM smartpermit.applications
 WHERE id=p_application_id FOR UPDATE;
 IF NOT FOUND OR v_app.status<>'APPROVED' THEN
  RAISE EXCEPTION 'Application is not approved';
 END IF;
 SELECT outcome INTO v_decision FROM smartpermit.decisions
 WHERE application_id=p_application_id;
 IF v_decision IS DISTINCT FROM 'APPROVED' OR EXISTS(
   SELECT 1 FROM smartpermit.application_requirements
   WHERE application_id=p_application_id AND required_snapshot
   AND verification_status<>'VERIFIED'
 ) THEN RAISE EXCEPTION 'Approval or requirements incomplete'; END IF;
 v_prefix:=CASE v_app.category_kind WHEN 'PERMIT' THEN 'PRM' ELSE 'LIC' END;
 v_issued:=transaction_timestamp();
 v_number:=smartpermit.next_number(v_prefix,v_issued);
 INSERT INTO smartpermit.issued_documents
  (application_id,document_number,kind,issued_by,issued_at,expires_at)
 VALUES(p_application_id,v_number,v_app.category_kind,p_actor_id,v_issued,
        v_issued+(v_app.validity_days_snapshot*interval '1 day'));
 UPDATE smartpermit.applications SET status='ISSUED'
 WHERE id=p_application_id;
 -- Issuance and status change each generate a same-transaction audit row.
END $$;
REVOKE ALL ON PROCEDURE smartpermit.issue_authorization(bigint) FROM PUBLIC;
COMMIT;
