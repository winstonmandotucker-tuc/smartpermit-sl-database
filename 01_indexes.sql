-- Execute after 00_schema.sql, on the dedicated SmartPermit database only.
BEGIN;
CREATE UNIQUE INDEX staff_login_ci_uq ON smartpermit.staff_users(lower(login));
CREATE INDEX category_requirements_category_idx ON smartpermit.category_requirements(category_id,sort_order);
CREATE INDEX applications_status_category_idx ON smartpermit.applications(status,category_id);
CREATE INDEX applications_applicant_created_idx ON smartpermit.applications(applicant_id,created_at DESC);
CREATE INDEX applications_prior_document_idx ON smartpermit.applications(prior_document_id)
 WHERE prior_document_id IS NOT NULL;
-- Rejection releases the slot; successful issuance retains it, preventing
-- repeated successor licenses from the same prior issuance inside its window.
CREATE UNIQUE INDEX applications_one_open_renewal_uq ON smartpermit.applications(prior_document_id)
 WHERE prior_document_id IS NOT NULL AND status IN
 ('DRAFT','SUBMITTED','NEEDS_EVIDENCE','UNDER_REVIEW','APPROVED','ISSUED');
CREATE INDEX application_requirements_category_idx ON smartpermit.application_requirements(category_requirement_id);
CREATE INDEX reviews_application_time_idx ON smartpermit.reviews(application_id,created_at);
CREATE INDEX issued_documents_expiry_idx ON smartpermit.issued_documents(expires_at);
CREATE INDEX audit_events_application_time_idx ON smartpermit.audit_events(application_id,recorded_at DESC);
COMMIT;
