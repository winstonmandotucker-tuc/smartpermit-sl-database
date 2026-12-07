-- Fictional classroom categories and applicants only. No passwords or staff logins.
-- Owner executes only in an authorized empty SmartPermit database.
BEGIN;
-- Fail closed before any insert. This script is deliberately one-time only.
DO $$
BEGIN
 IF current_database() <> 'smartpermit_sl_test'
    OR current_user <> 'smartpermit_owner' THEN
  RAISE EXCEPTION 'Unexpected seed target or execution role';
 END IF;
 IF EXISTS (SELECT 1 FROM smartpermit.categories)
    OR EXISTS (SELECT 1 FROM smartpermit.category_requirements)
    OR EXISTS (SELECT 1 FROM smartpermit.applicants) THEN
  RAISE EXCEPTION 'Seed target already has reference or applicant records';
 END IF;
END $$;
INSERT INTO smartpermit.categories(code,kind,name,validity_days) VALUES
 ('EVENT','PERMIT','Event Permit',7),
 ('TEMP_TRADE','PERMIT','Temporary Trading Permit',30),
 ('BUSINESS','LICENSE','Business Operating Licence',365),
 ('MARKET_TRADE','LICENSE','Market Trading Licence',365);
INSERT INTO smartpermit.category_requirements(category_id,code,label,required,sort_order)
SELECT c.id,v.code,v.label,true,v.sort_order
FROM (VALUES
 ('EVENT','EVENT_PLAN','Event location and schedule',1),
 ('EVENT','SAFETY_PLAN','Event safety plan',2),
 ('TEMP_TRADE','TRADE_SITE','Temporary trading location',1),
 ('TEMP_TRADE','TRADE_DATES','Requested trading dates',2),
 ('BUSINESS','BUSINESS_DETAILS','Business activity and address',1),
 ('BUSINESS','CONTACT_DETAILS','Owner contact details',2),
 ('MARKET_TRADE','STALL_LOCATION','Market stall location',1),
 ('MARKET_TRADE','TRADER_DETAILS','Trader contact details',2)
) AS v(category_code,code,label,sort_order)
JOIN smartpermit.categories c ON c.code=v.category_code;
INSERT INTO smartpermit.applicants(full_name,business_name,phone,email,address) VALUES
 ('Mabinty Kargbo','Kargbo Tailoring','+232 76 555 010',NULL,'Fictional Ward A, Freetown'),
 ('Sorie Kamara','Kamara Produce','+232 77 555 011',NULL,'Fictional Ward B, Freetown'),
 ('Hawa Sesay',NULL,'+232 78 555 012',NULL,'Fictional Ward C, Freetown');
-- No applications: each requires a securely provisioned real staff actor,
-- atomic numbering/checklist/audit routines, and a dedicated DB.
COMMIT;
