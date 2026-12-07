-- Source-only deployment patch. Requires separate owner authorization; do not run during P6K.
-- Existing function identity, ownership, triggers and grants are retained by OR REPLACE.
BEGIN;
DO $$
BEGIN
 IF current_database()<>'smartpermit_sl_test' OR current_user<>'smartpermit_owner' THEN
  RAISE EXCEPTION 'Unexpected evidence patch database or execution role';
 END IF;
END $$;
CREATE OR REPLACE FUNCTION smartpermit.guard_application() RETURNS trigger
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
COMMIT;
