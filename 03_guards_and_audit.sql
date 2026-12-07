-- Database invariants for authenticated per-staff PostgreSQL sessions.
BEGIN;
CREATE FUNCTION smartpermit.require_actor() RETURNS bigint
LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_actor bigint;
BEGIN
 -- session_user is the authenticated login, including inside SECURITY DEFINER.
 -- Unprivileged clients cannot SET SESSION AUTHORIZATION to another login.
 SELECT id INTO STRICT v_actor FROM smartpermit.staff_users
 WHERE db_role_name::text=session_user AND active;
 RETURN v_actor;
EXCEPTION WHEN no_data_found THEN RAISE EXCEPTION 'Active staff login required';
END $$;
-- Owner setup sessions are intentionally not staff sessions; protected writes
-- require a provisioned, authenticated per-staff DB role and narrow routine grant.

CREATE FUNCTION smartpermit.guard_application() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_kind text; v_category bigint; v_applicant bigint; v_expiry timestamptz;
        v_days integer; v_allowed boolean; v_role text;
BEGIN
 PERFORM smartpermit.require_actor();
 SELECT role_code INTO v_role FROM smartpermit.staff_users
 WHERE id=smartpermit.require_actor();
 IF TG_OP='DELETE' THEN
  IF OLD.status<>'DRAFT' OR v_role NOT IN ('CLERK','ADMIN') THEN
   RAISE EXCEPTION 'Only intake staff may delete an unsubmitted draft'; END IF;
  RETURN OLD;
 END IF;
 IF TG_OP='UPDATE' THEN
  IF (NEW.application_number,NEW.applicant_id,NEW.category_id,NEW.category_kind,
      NEW.validity_days_snapshot,NEW.prior_document_id,NEW.created_by,NEW.created_at,NEW.submitted_at)
     IS DISTINCT FROM
     (OLD.application_number,OLD.applicant_id,OLD.category_id,OLD.category_kind,
      OLD.validity_days_snapshot,OLD.prior_document_id,OLD.created_by,OLD.created_at,OLD.submitted_at)
     AND NOT (OLD.status='DRAFT' AND NEW.status='DRAFT'
              AND (NEW.application_number,NEW.category_id,NEW.category_kind,
                   NEW.validity_days_snapshot,NEW.prior_document_id,NEW.created_by,NEW.created_at,NEW.submitted_at)
                  IS NOT DISTINCT FROM
                  (OLD.application_number,OLD.category_id,OLD.category_kind,
                   OLD.validity_days_snapshot,OLD.prior_document_id,OLD.created_by,OLD.created_at,OLD.submitted_at))
     AND NOT (OLD.status='DRAFT' AND NEW.status='SUBMITTED'
              AND NEW.submitted_at IS NOT NULL
              AND (NEW.application_number,NEW.applicant_id,NEW.category_id,NEW.category_kind,
                   NEW.validity_days_snapshot,NEW.prior_document_id,NEW.created_by,NEW.created_at)
                  IS NOT DISTINCT FROM
                  (OLD.application_number,OLD.applicant_id,OLD.category_id,OLD.category_kind,
                   OLD.validity_days_snapshot,OLD.prior_document_id,OLD.created_by,OLD.created_at))
  THEN RAISE EXCEPTION 'Immutable application identity or submission time'; END IF;
  v_allowed :=
   (OLD.status='DRAFT' AND NEW.status='SUBMITTED') OR
   (OLD.status='SUBMITTED' AND NEW.status IN ('UNDER_REVIEW','NEEDS_EVIDENCE')) OR
   (OLD.status='UNDER_REVIEW' AND NEW.status IN ('NEEDS_EVIDENCE','APPROVED','REJECTED')) OR
   (OLD.status='NEEDS_EVIDENCE' AND NEW.status='SUBMITTED') OR
   (OLD.status='APPROVED' AND NEW.status='ISSUED') OR
   (OLD.status=NEW.status);
  IF NOT v_allowed THEN RAISE EXCEPTION 'Invalid application transition'; END IF;
  IF NEW.status<>OLD.status AND
    ((NEW.status IN ('UNDER_REVIEW','APPROVED','REJECTED','ISSUED','NEEDS_EVIDENCE')
       AND v_role NOT IN ('OFFICER','ADMIN'))
     OR (NEW.status='SUBMITTED' AND v_role NOT IN ('CLERK','ADMIN'))) THEN
    RAISE EXCEPTION 'Role cannot transition application';
  END IF;
 IF NEW.status='SUBMITTED' AND OLD.status IN ('DRAFT','NEEDS_EVIDENCE')
     AND (NOT EXISTS(SELECT 1 FROM smartpermit.application_requirements
       WHERE application_id=NEW.id AND required_snapshot)
       OR EXISTS(SELECT 1 FROM smartpermit.application_requirements
       WHERE application_id=NEW.id AND required_snapshot
         AND (evidence_name IS NULL OR btrim(evidence_name)=''
           OR evidence_mime IS NULL OR btrim(evidence_mime)=''
           OR evidence_bytes IS NULL
           OR evidence_sha256 IS NULL OR btrim(evidence_sha256)=''
           OR evidence_ref IS NULL OR btrim(evidence_ref)=''))
       ) THEN
    RAISE EXCEPTION 'Mandatory evidence missing';
  END IF;
  IF NEW.status IN ('APPROVED','REJECTED') AND NEW.status<>OLD.status
     AND NOT EXISTS(SELECT 1 FROM smartpermit.decisions
       WHERE application_id=NEW.id AND outcome=NEW.status) THEN
    RAISE EXCEPTION 'Matching final decision required';
  END IF;
  IF NEW.status='ISSUED' AND OLD.status<>'ISSUED'
     AND NOT EXISTS(SELECT 1 FROM smartpermit.issued_documents
       WHERE application_id=NEW.id) THEN
    RAISE EXCEPTION 'Matching issued document required';
  END IF;
  NEW.updated_at:=now();
 ELSE
  IF v_role NOT IN ('CLERK','ADMIN') OR NEW.created_by<>smartpermit.require_actor() THEN
   RAISE EXCEPTION 'Only intake staff may create application';
  END IF;
  IF NEW.status<>'DRAFT' OR NEW.submitted_at IS NOT NULL THEN
   RAISE EXCEPTION 'New application must be draft';
  END IF;
  SELECT kind,validity_days INTO v_kind,v_days
   FROM smartpermit.categories WHERE id=NEW.category_id AND active;
  IF v_kind IS NULL OR NEW.category_kind<>v_kind OR NEW.validity_days_snapshot<>v_days THEN
   RAISE EXCEPTION 'Category or validity snapshot mismatch';
  END IF;
  IF NEW.prior_document_id IS NOT NULL THEN
   SELECT d.kind,a.category_id,a.applicant_id,d.expires_at
    INTO v_kind,v_category,v_applicant,v_expiry
    FROM smartpermit.issued_documents d
    JOIN smartpermit.applications a ON a.id=d.application_id
    WHERE d.id=NEW.prior_document_id FOR UPDATE OF d;
   IF NOT FOUND OR v_kind<>'LICENSE' OR NEW.category_kind<>'LICENSE'
      OR v_category<>NEW.category_id OR v_applicant<>NEW.applicant_id
      OR now()<v_expiry-interval '30 days' OR now()>=v_expiry THEN
    RAISE EXCEPTION 'Renewal source or 30-day window invalid';
   END IF;
  END IF;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER applications_guard BEFORE INSERT OR UPDATE OR DELETE ON smartpermit.applications
 FOR EACH ROW EXECUTE FUNCTION smartpermit.guard_application();

CREATE FUNCTION smartpermit.guard_requirement() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_status text; v_required boolean; v_label text; v_active boolean;
BEGIN
 PERFORM smartpermit.require_actor();
 IF TG_OP='DELETE' THEN
  SELECT status INTO v_status FROM smartpermit.applications WHERE id=OLD.application_id FOR UPDATE;
  IF v_status<>'DRAFT' OR smartpermit.require_actor() NOT IN
    (SELECT id FROM smartpermit.staff_users WHERE role_code IN ('CLERK','ADMIN')) THEN
   RAISE EXCEPTION 'Only draft checklists may be deleted by intake staff'; END IF;
  RETURN OLD;
 END IF;
 SELECT status INTO v_status FROM smartpermit.applications
 WHERE id=NEW.application_id FOR UPDATE;
 IF v_status NOT IN ('DRAFT','SUBMITTED','NEEDS_EVIDENCE','UNDER_REVIEW') THEN
  RAISE EXCEPTION 'Checklist is closed';
 END IF;
 IF TG_OP='INSERT' THEN
  IF v_status<>'DRAFT' THEN RAISE EXCEPTION 'Checklist snapshots must be created in draft'; END IF;
  SELECT label,required,active INTO v_label,v_required,v_active
   FROM smartpermit.category_requirements WHERE id=NEW.category_requirement_id;
  IF NOT v_active OR NEW.label_snapshot<>v_label OR NEW.required_snapshot<>v_required
      OR NEW.verification_status<>'PENDING' THEN
   RAISE EXCEPTION 'Checklist snapshot mismatch';
  END IF;
 ELSE
  IF v_status='DRAFT' AND NEW.verification_status<>'PENDING' THEN
   RAISE EXCEPTION 'Verification requires an active review';
  END IF;
  IF NEW.verification_status<>'PENDING' AND v_status<>'UNDER_REVIEW' THEN
   RAISE EXCEPTION 'Verification requires an active review';
  END IF;
  IF NEW.verification_status='PENDING' AND
     (NEW.evidence_name,NEW.evidence_mime,NEW.evidence_bytes,NEW.evidence_sha256,NEW.evidence_ref)
     IS DISTINCT FROM
     (OLD.evidence_name,OLD.evidence_mime,OLD.evidence_bytes,OLD.evidence_sha256,OLD.evidence_ref)
     AND v_status NOT IN ('DRAFT','NEEDS_EVIDENCE') THEN
   RAISE EXCEPTION 'Evidence correction requires draft or needs-evidence state';
  END IF;
  IF (NEW.application_id,NEW.category_id,NEW.category_requirement_id,
      NEW.label_snapshot,NEW.required_snapshot)
     IS DISTINCT FROM
     (OLD.application_id,OLD.category_id,OLD.category_requirement_id,
      OLD.label_snapshot,OLD.required_snapshot) THEN
   RAISE EXCEPTION 'Historical checklist fields are immutable';
  END IF;
  IF (NEW.verification_status,NEW.verified_by,NEW.verified_at) IS DISTINCT FROM
     (OLD.verification_status,OLD.verified_by,OLD.verified_at)
     AND NEW.verification_status='PENDING' AND
     (NEW.evidence_name,NEW.evidence_mime,NEW.evidence_bytes,NEW.evidence_sha256,NEW.evidence_ref)
       IS NOT DISTINCT FROM
     (OLD.evidence_name,OLD.evidence_mime,OLD.evidence_bytes,OLD.evidence_sha256,OLD.evidence_ref)
  THEN RAISE EXCEPTION 'Verification reset requires corrected evidence'; END IF;
  IF NEW.verification_status<>'PENDING' THEN
   IF NEW.verified_by<>smartpermit.require_actor()
      OR NOT EXISTS(SELECT 1 FROM smartpermit.staff_users
       WHERE id=NEW.verified_by AND role_code IN ('OFFICER','ADMIN')) THEN
    RAISE EXCEPTION 'Authorized verifier required';
   END IF;
  END IF;
  IF (NEW.evidence_name,NEW.evidence_mime,NEW.evidence_bytes,NEW.evidence_sha256,NEW.evidence_ref)
     IS DISTINCT FROM
     (OLD.evidence_name,OLD.evidence_mime,OLD.evidence_bytes,OLD.evidence_sha256,OLD.evidence_ref)
     AND NEW.verification_status<>'PENDING' THEN
    RAISE EXCEPTION 'New evidence must be reverified';
  END IF;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER requirements_guard BEFORE INSERT OR UPDATE OR DELETE ON smartpermit.application_requirements
 FOR EACH ROW EXECUTE FUNCTION smartpermit.guard_requirement();

CREATE FUNCTION smartpermit.guard_review() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog,smartpermit AS $$
BEGIN
 PERFORM smartpermit.require_actor();
 IF TG_OP<>'INSERT' THEN RAISE EXCEPTION 'Review history immutable'; END IF;
 IF NEW.reviewer_id<>smartpermit.require_actor()
    OR NOT EXISTS(SELECT 1 FROM smartpermit.staff_users
       WHERE id=NEW.reviewer_id AND role_code IN ('OFFICER','ADMIN'))
    OR NOT EXISTS(SELECT 1 FROM smartpermit.applications
       WHERE id=NEW.application_id AND status='UNDER_REVIEW') THEN
  RAISE EXCEPTION 'Review requires officer context and active review';
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER reviews_guard BEFORE INSERT OR UPDATE OR DELETE ON smartpermit.reviews
 FOR EACH ROW EXECUTE FUNCTION smartpermit.guard_review();

CREATE FUNCTION smartpermit.guard_decision() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog,smartpermit AS $$
 DECLARE v_status text; v_role text;
BEGIN
 PERFORM smartpermit.require_actor();
 IF TG_OP<>'INSERT' THEN RAISE EXCEPTION 'Final decision immutable'; END IF;
 IF NEW.officer_id<>smartpermit.require_actor() THEN RAISE EXCEPTION 'Actor mismatch'; END IF;
 SELECT role_code INTO v_role FROM smartpermit.staff_users WHERE id=NEW.officer_id;
 IF v_role NOT IN ('OFFICER','ADMIN') THEN RAISE EXCEPTION 'Officer role required'; END IF;
 SELECT status INTO v_status FROM smartpermit.applications
 WHERE id=NEW.application_id FOR UPDATE;
 IF v_status IS DISTINCT FROM 'UNDER_REVIEW'
    OR NOT EXISTS(SELECT 1 FROM smartpermit.reviews WHERE application_id=NEW.application_id)
    OR (NEW.outcome='APPROVED' AND EXISTS(
      SELECT 1 FROM smartpermit.application_requirements
      WHERE application_id=NEW.application_id AND required_snapshot
        AND verification_status<>'VERIFIED'))
    OR (NEW.outcome='APPROVED' AND NOT EXISTS(
      SELECT 1 FROM smartpermit.application_requirements
      WHERE application_id=NEW.application_id AND required_snapshot)) THEN
  RAISE EXCEPTION 'Decision requires review; approval requires verified mandatory checklist';
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER decisions_guard BEFORE INSERT OR UPDATE OR DELETE ON smartpermit.decisions
 FOR EACH ROW EXECUTE FUNCTION smartpermit.guard_decision();

CREATE FUNCTION smartpermit.guard_issuance() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_kind text; v_days integer; v_status text; v_decision text;
BEGIN
 PERFORM smartpermit.require_actor();
 IF TG_OP<>'INSERT' THEN RAISE EXCEPTION 'Issued authorization immutable'; END IF;
 IF NEW.issued_by<>smartpermit.require_actor() THEN RAISE EXCEPTION 'Actor mismatch'; END IF;
 SELECT a.category_kind,a.validity_days_snapshot,a.status,d.outcome
  INTO v_kind,v_days,v_status,v_decision
  FROM smartpermit.applications a LEFT JOIN smartpermit.decisions d
   ON d.application_id=a.id
  WHERE a.id=NEW.application_id FOR UPDATE OF a;
 IF v_status IS DISTINCT FROM 'APPROVED'
    OR v_decision IS DISTINCT FROM 'APPROVED' OR NEW.kind IS DISTINCT FROM v_kind
    OR NEW.expires_at<>NEW.issued_at+(v_days*interval '1 day')
    OR NEW.issued_at<>transaction_timestamp()
    OR EXISTS(SELECT 1 FROM smartpermit.application_requirements
      WHERE application_id=NEW.application_id AND required_snapshot
        AND verification_status<>'VERIFIED') THEN
  RAISE EXCEPTION 'Issuance requires matching valid approval';
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER issuance_guard BEFORE INSERT OR UPDATE OR DELETE ON smartpermit.issued_documents
 FOR EACH ROW EXECUTE FUNCTION smartpermit.guard_issuance();

CREATE FUNCTION smartpermit.audit_change() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_row record; v_app bigint; v_actor bigint;
        v_old_state text; v_new_state text;
BEGIN
 v_actor:=smartpermit.require_actor();
 IF TG_OP='DELETE' THEN v_row:=OLD; ELSE v_row:=NEW; END IF;
 IF TG_TABLE_NAME='applications' THEN
  IF TG_OP='DELETE' THEN v_app:=NULL; ELSE v_app:=v_row.id; END IF;
  IF TG_OP<>'INSERT' THEN v_old_state:=OLD.status; END IF;
  IF TG_OP<>'DELETE' THEN v_new_state:=NEW.status; END IF;
 ELSIF TG_TABLE_NAME IN ('application_requirements','reviews','decisions','issued_documents')
 THEN v_app:=v_row.application_id;
 ELSE v_app:=NULL; END IF;
 INSERT INTO smartpermit.audit_events
  (actor_id,application_id,entity_type,entity_id,action,old_state,new_state)
 VALUES(v_actor,v_app,TG_TABLE_NAME,v_row.id,TG_OP,v_old_state,v_new_state);
 RETURN NULL;
END $$;
CREATE TRIGGER audit_applications AFTER INSERT OR UPDATE OR DELETE ON smartpermit.applications
 FOR EACH ROW EXECUTE FUNCTION smartpermit.audit_change();
CREATE TRIGGER audit_requirements AFTER INSERT OR UPDATE OR DELETE ON smartpermit.application_requirements
 FOR EACH ROW EXECUTE FUNCTION smartpermit.audit_change();
CREATE TRIGGER audit_reviews AFTER INSERT OR UPDATE OR DELETE ON smartpermit.reviews
 FOR EACH ROW EXECUTE FUNCTION smartpermit.audit_change();
CREATE TRIGGER audit_decisions AFTER INSERT OR UPDATE OR DELETE ON smartpermit.decisions
 FOR EACH ROW EXECUTE FUNCTION smartpermit.audit_change();
CREATE TRIGGER audit_issuance AFTER INSERT OR UPDATE OR DELETE ON smartpermit.issued_documents
 FOR EACH ROW EXECUTE FUNCTION smartpermit.audit_change();
CREATE FUNCTION smartpermit.reject_audit_mutation() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
 IF TG_OP='UPDATE' AND OLD.application_id IS NOT NULL AND NEW.application_id IS NULL
  AND (NEW.id,NEW.actor_id,NEW.entity_type,NEW.entity_id,NEW.action,
       NEW.old_state,NEW.new_state,NEW.reason,NEW.recorded_at)
      IS NOT DISTINCT FROM
      (OLD.id,OLD.actor_id,OLD.entity_type,OLD.entity_id,OLD.action,
       OLD.old_state,OLD.new_state,OLD.reason,OLD.recorded_at)
 THEN RETURN NEW; END IF;
 RAISE EXCEPTION 'Audit history is append only';
END $$;
CREATE TRIGGER audit_append_only BEFORE UPDATE OR DELETE ON smartpermit.audit_events
 FOR EACH ROW EXECUTE FUNCTION smartpermit.reject_audit_mutation();
-- Deferred cross-table state check: the decision/issuance and status must
-- agree at COMMIT, while allowing the protected routine to write both rows.
CREATE FUNCTION smartpermit.check_case_completion() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_id bigint; v_status text; v_decision text; v_issued boolean;
BEGIN
 IF TG_TABLE_NAME='applications' THEN v_id:=NEW.id;
 ELSE v_id:=NEW.application_id; END IF;
 SELECT status INTO v_status FROM smartpermit.applications WHERE id=v_id;
 SELECT outcome INTO v_decision FROM smartpermit.decisions WHERE application_id=v_id;
 SELECT EXISTS(SELECT 1 FROM smartpermit.issued_documents WHERE application_id=v_id)
 INTO v_issued;
 IF (v_decision IS NOT NULL AND v_status IS DISTINCT FROM
       CASE WHEN v_decision='APPROVED' AND v_issued THEN 'ISSUED'
            ELSE v_decision END)
    OR (v_status IN ('APPROVED','REJECTED','ISSUED') AND v_decision IS NULL)
    OR (v_issued AND v_status IS DISTINCT FROM 'ISSUED') THEN
  RAISE EXCEPTION 'Decision, issuance and case state must agree at commit';
 END IF;
 RETURN NULL;
END $$;
CREATE CONSTRAINT TRIGGER applications_completion
 AFTER INSERT OR UPDATE ON smartpermit.applications DEFERRABLE INITIALLY DEFERRED
 FOR EACH ROW EXECUTE FUNCTION smartpermit.check_case_completion();
CREATE CONSTRAINT TRIGGER decisions_completion
 AFTER INSERT ON smartpermit.decisions DEFERRABLE INITIALLY DEFERRED
 FOR EACH ROW EXECUTE FUNCTION smartpermit.check_case_completion();
CREATE CONSTRAINT TRIGGER issued_completion
 AFTER INSERT ON smartpermit.issued_documents DEFERRABLE INITIALLY DEFERRED
 FOR EACH ROW EXECUTE FUNCTION smartpermit.check_case_completion();
COMMIT;
