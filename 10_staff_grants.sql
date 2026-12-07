-- OPTIONAL DEPLOYMENT SCRIPT, NOT executable until individually authenticated
-- PostgreSQL staff logins and these NOLOGIN privilege groups are provisioned.
-- Run as the schema owner after 09_security_boundary.sql, never as the desktop app.
-- No table, sequence, owner, CREATE, or role-administration privileges are granted.
BEGIN;
GRANT USAGE ON SCHEMA smartpermit TO smartpermit_admin,smartpermit_clerk,smartpermit_officer;
GRANT EXECUTE ON FUNCTION smartpermit.current_staff_identity()
 TO smartpermit_admin,smartpermit_clerk,smartpermit_officer;
GRANT SELECT ON smartpermit.applicants,smartpermit.categories,
 smartpermit.category_requirements,smartpermit.applications,
 smartpermit.application_requirements,smartpermit.reviews,
 smartpermit.decisions,smartpermit.issued_documents,
 smartpermit.v_authorization_register TO smartpermit_admin,smartpermit_clerk,smartpermit_officer;
GRANT SELECT ON smartpermit.audit_events TO smartpermit_admin;
GRANT EXECUTE ON FUNCTION smartpermit.create_applicant(text,text,text,text,text),
 smartpermit.update_applicant(bigint,text,text,text,text,text),
 smartpermit.create_application(bigint,bigint,bigint),
 smartpermit.start_license_renewal(bigint),
 smartpermit.correct_evidence(bigint,text,text,bigint,text,text),
 smartpermit.submit_application(bigint),
 smartpermit.update_draft_applicant(bigint,bigint),
 smartpermit.delete_draft(bigint)
 TO smartpermit_admin,smartpermit_clerk;
GRANT EXECUTE ON FUNCTION smartpermit.delete_applicant(bigint),
 smartpermit.create_category(text,text,text,integer),
 smartpermit.update_category(bigint,text,integer,boolean),
 smartpermit.set_category_requirement(bigint,text,text,boolean,boolean)
 TO smartpermit_admin;
GRANT EXECUTE ON FUNCTION smartpermit.deactivate_staff(bigint) TO smartpermit_admin;
GRANT EXECUTE ON FUNCTION smartpermit.begin_review(bigint),
 smartpermit.verify_requirement(bigint,text),
 smartpermit.record_review(bigint,text),
 smartpermit.request_correction(bigint,text),
 smartpermit.approve_application(bigint),
 smartpermit.reject_application(bigint,text),
 smartpermit.finalize_review(bigint,text,text)
 TO smartpermit_admin,smartpermit_officer;
GRANT EXECUTE ON PROCEDURE smartpermit.issue_authorization(bigint)
 TO smartpermit_admin,smartpermit_officer;
GRANT EXECUTE ON FUNCTION smartpermit.license_expiry_bucket(timestamptz,timestamptz)
 TO smartpermit_admin,smartpermit_clerk,smartpermit_officer;
COMMIT;
