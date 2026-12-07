-- READ-ONLY query examples. Owner can run on dedicated fictional database.
-- SELECT / INNER JOIN
SELECT d.document_number,ap.full_name,c.name,dc.outcome
FROM smartpermit.issued_documents d
INNER JOIN smartpermit.applications a ON a.id=d.application_id
INNER JOIN smartpermit.applicants ap ON ap.id=a.applicant_id
INNER JOIN smartpermit.categories c ON c.id=a.category_id
INNER JOIN smartpermit.decisions dc ON dc.application_id=a.id;
-- LEFT JOIN: undecided cases remain visible
SELECT a.application_number,dc.outcome
FROM smartpermit.applications a
LEFT JOIN smartpermit.decisions dc ON dc.application_id=a.id;
-- RIGHT JOIN: even categories with zero applications remain visible
SELECT c.name,count(a.id) AS applications_count
FROM smartpermit.applications a
RIGHT JOIN smartpermit.categories c ON c.id=a.category_id
GROUP BY c.id,c.name;
SELECT * FROM smartpermit.v_authorization_register ORDER BY expires_at;
SELECT smartpermit.license_expiry_bucket(transaction_timestamp()+interval '10 days',
                                        transaction_timestamp()) AS bucket;
-- For later isolated test: EXPLAIN SELECT * FROM smartpermit.issued_documents
-- WHERE expires_at < transaction_timestamp()+interval '30 days';
