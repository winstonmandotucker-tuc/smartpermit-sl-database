-- Source only. Install as a non-login owner on a dedicated database.
-- Every routine authenticates session_user through staff_users; never accept actor IDs.
BEGIN;
CREATE FUNCTION smartpermit.require_role(VARIADIC p_roles text[]) RETURNS bigint
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_actor bigint; v_role text;
BEGIN
 v_actor:=smartpermit.require_actor();
 SELECT role_code INTO v_role FROM smartpermit.staff_users WHERE id=v_actor AND active;
 IF v_role IS NULL OR NOT (v_role=ANY(p_roles)) THEN
  RAISE EXCEPTION 'Staff role is not authorized';
 END IF;
 RETURN v_actor;
END $$;

CREATE FUNCTION smartpermit.create_applicant(p_name text,p_business text,p_phone text,p_email text,p_address text)
RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_actor bigint; v_id bigint;
BEGIN
 v_actor:=smartpermit.require_role('ADMIN','CLERK');
 INSERT INTO smartpermit.applicants(full_name,business_name,phone,email,address)
 VALUES(p_name,p_business,p_phone,p_email,p_address) RETURNING id INTO v_id;
 INSERT INTO smartpermit.audit_events(actor_id,entity_type,entity_id,action)
 VALUES(v_actor,'applicants',v_id,'INSERT');
 RETURN v_id;
END $$;
CREATE FUNCTION smartpermit.update_applicant(p_id bigint,p_name text,p_business text,p_phone text,p_email text,p_address text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_actor bigint;
BEGIN
 v_actor:=smartpermit.require_role('ADMIN','CLERK');
 UPDATE smartpermit.applicants SET full_name=p_name,business_name=p_business,
  phone=p_phone,email=p_email,address=p_address,updated_at=now() WHERE id=p_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Applicant not found'; END IF;
 INSERT INTO smartpermit.audit_events(actor_id,entity_type,entity_id,action)
 VALUES(v_actor,'applicants',p_id,'UPDATE');
END $$;
CREATE FUNCTION smartpermit.delete_applicant(p_id bigint)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_actor bigint;
BEGIN
 v_actor:=smartpermit.require_role('ADMIN');
 -- Deletes only unreferenced applicants; the audit row retains the entity ID.
 DELETE FROM smartpermit.applicants WHERE id=p_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Applicant not found'; END IF;
 INSERT INTO smartpermit.audit_events(actor_id,entity_type,entity_id,action)
 VALUES(v_actor,'applicants',p_id,'DELETE');
END $$;
CREATE FUNCTION smartpermit.create_category(p_code text,p_kind text,p_name text,p_days integer)
RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_actor bigint; v_id bigint;
BEGIN
 v_actor:=smartpermit.require_role('ADMIN');
 INSERT INTO smartpermit.categories(code,kind,name,validity_days)
 VALUES(p_code,p_kind,p_name,p_days) RETURNING id INTO v_id;
 INSERT INTO smartpermit.audit_events(actor_id,entity_type,entity_id,action)
 VALUES(v_actor,'categories',v_id,'INSERT');
 RETURN v_id;
END $$;
CREATE FUNCTION smartpermit.update_category(p_id bigint,p_name text,p_days integer,p_active boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_actor bigint;
BEGIN
 v_actor:=smartpermit.require_role('ADMIN');
 UPDATE smartpermit.categories SET name=p_name,validity_days=p_days,active=p_active WHERE id=p_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Category not found'; END IF;
 INSERT INTO smartpermit.audit_events(actor_id,entity_type,entity_id,action)
 VALUES(v_actor,'categories',p_id,'UPDATE');
END $$;
CREATE FUNCTION smartpermit.set_category_requirement(p_category bigint,p_code text,p_label text,p_required boolean,p_active boolean)
RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_actor bigint; v_id bigint;
BEGIN
 v_actor:=smartpermit.require_role('ADMIN');
 INSERT INTO smartpermit.category_requirements(category_id,code,label,required,active)
 VALUES(p_category,p_code,p_label,p_required,p_active)
 ON CONFLICT (category_id,code) DO UPDATE SET label=excluded.label,
  required=excluded.required,active=excluded.active RETURNING id INTO v_id;
 INSERT INTO smartpermit.audit_events(actor_id,entity_type,entity_id,action)
 VALUES(v_actor,'category_requirements',v_id,'UPSERT');
 RETURN v_id;
END $$;

CREATE FUNCTION smartpermit.create_application(p_applicant bigint,p_category bigint,p_prior_document bigint DEFAULT NULL)
RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_actor bigint; v_kind text; v_days integer; v_id bigint; v_number text;
 v_source record;
BEGIN
 v_actor:=smartpermit.require_role('ADMIN','CLERK');
 IF p_prior_document IS NOT NULL THEN
  SELECT d.kind,d.expires_at,a.applicant_id,a.category_id INTO v_source
  FROM smartpermit.issued_documents d JOIN smartpermit.applications a ON a.id=d.application_id
  WHERE d.id=p_prior_document FOR UPDATE OF d;
  IF NOT FOUND OR v_source.kind<>'LICENSE' OR v_source.applicant_id<>p_applicant
   OR v_source.category_id<>p_category OR now()<v_source.expires_at-interval '30 days'
   OR now()>=v_source.expires_at THEN RAISE EXCEPTION 'Renewal is not eligible'; END IF;
 END IF;
 SELECT kind,validity_days INTO v_kind,v_days FROM smartpermit.categories
 WHERE id=p_category AND active FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Active category required'; END IF;
 -- Freeze the template rows while the draft checklist is created.
 PERFORM 1 FROM smartpermit.category_requirements
 WHERE category_id=p_category AND active FOR SHARE;
 IF NOT EXISTS (SELECT 1 FROM smartpermit.category_requirements
   WHERE category_id=p_category AND active AND required) THEN
  RAISE EXCEPTION 'Category needs at least one mandatory requirement';
 END IF;
 v_number:=smartpermit.next_number('APP',transaction_timestamp());
 INSERT INTO smartpermit.applications(application_number,applicant_id,category_id,
  category_kind,validity_days_snapshot,prior_document_id,created_by)
 VALUES(v_number,p_applicant,p_category,v_kind,v_days,p_prior_document,v_actor)
 RETURNING id INTO v_id;
 INSERT INTO smartpermit.application_requirements(application_id,category_id,
  category_requirement_id,label_snapshot,required_snapshot)
 SELECT v_id,p_category,id,label,required FROM smartpermit.category_requirements
 WHERE category_id=p_category AND active ORDER BY sort_order,id;
 RETURN v_id;
END $$;
CREATE FUNCTION smartpermit.start_license_renewal(p_document bigint)
RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_applicant bigint; v_category bigint;
BEGIN
 PERFORM smartpermit.require_role('ADMIN','CLERK');
 SELECT a.applicant_id,a.category_id INTO v_applicant,v_category
 FROM smartpermit.issued_documents d JOIN smartpermit.applications a ON a.id=d.application_id
 WHERE d.id=p_document FOR UPDATE OF d;
 IF NOT FOUND THEN RAISE EXCEPTION 'Prior document not found'; END IF;
 RETURN smartpermit.create_application(v_applicant,v_category,p_document);
END $$;

CREATE FUNCTION smartpermit.correct_evidence(p_requirement bigint,p_name text,p_mime text,
 p_bytes bigint,p_sha256 text,p_ref text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_app bigint; v_status text;
BEGIN
 PERFORM smartpermit.require_role('ADMIN','CLERK');
 SELECT application_id INTO v_app FROM smartpermit.application_requirements WHERE id=p_requirement;
 IF NOT FOUND THEN RAISE EXCEPTION 'Requirement not found'; END IF;
 SELECT status INTO v_status FROM smartpermit.applications WHERE id=v_app FOR UPDATE;
 IF v_status NOT IN ('DRAFT','NEEDS_EVIDENCE') THEN RAISE EXCEPTION 'Corrections are closed'; END IF;
 UPDATE smartpermit.application_requirements SET evidence_name=p_name,evidence_mime=p_mime,
  evidence_bytes=p_bytes,evidence_sha256=p_sha256,evidence_ref=p_ref,
  verification_status='PENDING',verified_by=NULL,verified_at=NULL
 WHERE id=p_requirement;
END $$;
CREATE FUNCTION smartpermit.submit_application(p_application bigint) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_status text;
BEGIN
 PERFORM smartpermit.require_role('ADMIN','CLERK');
 SELECT status INTO v_status FROM smartpermit.applications WHERE id=p_application FOR UPDATE;
 IF v_status NOT IN ('DRAFT','NEEDS_EVIDENCE') THEN RAISE EXCEPTION 'Case is not submit-ready'; END IF;
 UPDATE smartpermit.applications SET status='SUBMITTED',
  submitted_at=COALESCE(submitted_at,transaction_timestamp()) WHERE id=p_application;
END $$;
CREATE FUNCTION smartpermit.begin_review(p_application bigint) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
BEGIN
 PERFORM smartpermit.require_role('ADMIN','OFFICER');
 UPDATE smartpermit.applications SET status='UNDER_REVIEW'
 WHERE id=p_application AND status='SUBMITTED';
 IF NOT FOUND THEN RAISE EXCEPTION 'Submitted case required'; END IF;
END $$;
CREATE FUNCTION smartpermit.verify_requirement(p_requirement bigint,p_outcome text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_actor bigint; v_app bigint;
BEGIN
 v_actor:=smartpermit.require_role('ADMIN','OFFICER');
 IF p_outcome NOT IN ('VERIFIED','FAILED') OR p_outcome IS NULL THEN
  RAISE EXCEPTION 'Verification outcome invalid'; END IF;
 SELECT application_id INTO v_app FROM smartpermit.application_requirements WHERE id=p_requirement;
 IF NOT FOUND THEN RAISE EXCEPTION 'Requirement not found'; END IF;
 PERFORM 1 FROM smartpermit.applications WHERE id=v_app AND status='UNDER_REVIEW' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Active review required'; END IF;
 UPDATE smartpermit.application_requirements SET verification_status=p_outcome,
  verified_by=v_actor,verified_at=transaction_timestamp() WHERE id=p_requirement;
END $$;
CREATE FUNCTION smartpermit.record_review(p_application bigint,p_notes text) RETURNS bigint
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_actor bigint; v_id bigint;
BEGIN
 v_actor:=smartpermit.require_role('ADMIN','OFFICER');
 PERFORM 1 FROM smartpermit.applications WHERE id=p_application AND status='UNDER_REVIEW' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Active review required'; END IF;
 INSERT INTO smartpermit.reviews(application_id,reviewer_id,notes)
 VALUES(p_application,v_actor,p_notes) RETURNING id INTO v_id;
 RETURN v_id;
END $$;
CREATE FUNCTION smartpermit.request_correction(p_application bigint,p_notes text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
BEGIN
 PERFORM smartpermit.require_role('ADMIN','OFFICER');
 PERFORM smartpermit.record_review(p_application,p_notes);
 UPDATE smartpermit.applications SET status='NEEDS_EVIDENCE'
 WHERE id=p_application AND status='UNDER_REVIEW';
END $$;
CREATE FUNCTION smartpermit.finalize_review(p_application bigint,p_outcome text,p_reason text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_actor bigint;
BEGIN
 v_actor:=smartpermit.require_role('ADMIN','OFFICER');
 IF p_outcome IS NULL OR p_outcome NOT IN ('APPROVED','REJECTED') THEN
  RAISE EXCEPTION 'Invalid decision'; END IF;
 PERFORM 1 FROM smartpermit.applications WHERE id=p_application AND status='UNDER_REVIEW' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Active review required'; END IF;
 INSERT INTO smartpermit.decisions(application_id,officer_id,outcome,reason)
 VALUES(p_application,v_actor,p_outcome,p_reason);
 UPDATE smartpermit.applications SET status=p_outcome WHERE id=p_application;
END $$;
CREATE FUNCTION smartpermit.approve_application(p_application bigint) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
BEGIN
 PERFORM smartpermit.finalize_review(p_application,'APPROVED',NULL);
END $$;
CREATE FUNCTION smartpermit.reject_application(p_application bigint,p_reason text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
BEGIN
 PERFORM smartpermit.finalize_review(p_application,'REJECTED',p_reason);
END $$;
-- Draft edits deliberately change only the applicant; category/template revisions require a fresh draft.
CREATE FUNCTION smartpermit.update_draft_applicant(p_application bigint,p_applicant bigint)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
BEGIN
 PERFORM smartpermit.require_role('ADMIN','CLERK');
 PERFORM 1 FROM smartpermit.applications WHERE id=p_application AND status='DRAFT' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Editable draft required'; END IF;
 IF EXISTS (SELECT 1 FROM smartpermit.applications WHERE id=p_application AND prior_document_id IS NOT NULL)
 THEN RAISE EXCEPTION 'Renewal applicant is fixed by prior authorization'; END IF;
 UPDATE smartpermit.applications SET applicant_id=p_applicant WHERE id=p_application;
END $$;
CREATE FUNCTION smartpermit.delete_draft(p_application bigint) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
BEGIN
 PERFORM smartpermit.require_role('ADMIN','CLERK');
 PERFORM 1 FROM smartpermit.applications WHERE id=p_application AND status='DRAFT' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Unsubmitted draft required'; END IF;
 DELETE FROM smartpermit.application_requirements WHERE application_id=p_application;
 -- FK SET NULL keeps old audit rows and their stable entity_type/entity_id.
 DELETE FROM smartpermit.applications WHERE id=p_application;
END $$;
-- PostgreSQL LOGIN creation, role changes and activation are owner-only.
-- Administrators may disable an existing mapping but cannot remove the last active admin.
CREATE FUNCTION smartpermit.deactivate_staff(p_staff bigint) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_actor bigint; v_role text; v_active boolean;
BEGIN
 v_actor:=smartpermit.require_role('ADMIN');
 -- Serialize admin disable operations, including attempts on different staff rows.
 PERFORM 1 FROM smartpermit.staff_users WHERE role_code='ADMIN' ORDER BY id FOR UPDATE;
 SELECT role_code,active INTO v_role,v_active FROM smartpermit.staff_users
 WHERE id=p_staff FOR UPDATE;
 IF NOT FOUND OR NOT v_active THEN RAISE EXCEPTION 'Active staff mapping required'; END IF;
 IF v_role='ADMIN' AND
   (SELECT count(*) FROM smartpermit.staff_users WHERE role_code='ADMIN' AND active)<=1
 THEN RAISE EXCEPTION 'Final active administrator cannot be deactivated'; END IF;
 UPDATE smartpermit.staff_users SET active=false WHERE id=p_staff;
 INSERT INTO smartpermit.audit_events(actor_id,entity_type,entity_id,action)
 VALUES(v_actor,'staff_users',p_staff,'DEACTIVATE');
END $$;
COMMIT;
