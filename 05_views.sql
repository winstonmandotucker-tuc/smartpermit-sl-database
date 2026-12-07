BEGIN;
CREATE VIEW smartpermit.v_authorization_register AS
 SELECT d.id AS issued_id,d.document_number,d.kind,a.application_number,
        ap.full_name,ap.business_name,c.name AS category_name,
        d.issued_at,d.expires_at,
        CASE WHEN transaction_timestamp()<d.issued_at THEN 'UPCOMING'
             WHEN transaction_timestamp()>=d.expires_at THEN 'EXPIRED'
             ELSE 'ACTIVE' END AS validity,
        a.prior_document_id
 FROM smartpermit.issued_documents d
 JOIN smartpermit.applications a ON a.id=d.application_id
 JOIN smartpermit.applicants ap ON ap.id=a.applicant_id
 JOIN smartpermit.categories c ON c.id=a.category_id;
COMMIT;
