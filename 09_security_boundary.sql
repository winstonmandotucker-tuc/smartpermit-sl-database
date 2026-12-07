-- OWNER review script; no CREATE ROLE or GRANT to a shared application login.
-- PostgreSQL PUBLIC may inherit default function EXECUTE privileges; revoke
-- schema access and all protected function/procedure execution explicitly.
BEGIN;
REVOKE ALL ON SCHEMA smartpermit FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA smartpermit FROM PUBLIC;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA smartpermit FROM PUBLIC;
REVOKE ALL ON ALL ROUTINES IN SCHEMA smartpermit FROM PUBLIC;
ALTER DEFAULT PRIVILEGES IN SCHEMA smartpermit REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
-- Future role creation/grants are intentionally absent until a trusted,
-- server-verified identity mechanism is designed and separately authorized.
COMMIT;
