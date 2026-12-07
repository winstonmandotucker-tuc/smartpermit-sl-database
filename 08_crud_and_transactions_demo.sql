-- OWNER-ONLY TEMPLATE for a separately authorized, disposable SmartPermit DB.
-- Never run this file as setup or against a populated/production database.
-- SQL here is intentionally transaction-scoped and rolled back. Use a fictional
-- applicant row created by 06_seed_fictional.sql for SELECT/UPDATE/DELETE examples.
BEGIN;
CREATE TEMP TABLE demo_applicant_id(id bigint PRIMARY KEY) ON COMMIT DROP;
WITH created AS (
 INSERT INTO smartpermit.applicants(full_name,phone,address)
 VALUES ('Fictional Demo Applicant','+232 79 555 099','Fictional Ward D, Freetown')
 RETURNING id
)
INSERT INTO demo_applicant_id SELECT id FROM created;
SELECT a.id,a.full_name FROM smartpermit.applicants a
JOIN demo_applicant_id x ON x.id=a.id;
UPDATE smartpermit.applicants a SET phone='+232 79 555 098'
FROM demo_applicant_id x WHERE a.id=x.id;
DELETE FROM smartpermit.applicants a USING demo_applicant_id x WHERE a.id=x.id;
ROLLBACK;
-- Later tests: separate BEGIN; CALL issue_authorization(...); COMMIT after
-- authenticated actor provisioning, and BEGIN; invalid issue; ROLLBACK.
-- Protected writes remain blocked for the application role at Phase 002A.
