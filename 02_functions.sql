-- Owner-only write helper and public-safe read-only academic reporting function.
BEGIN;
CREATE FUNCTION smartpermit.next_number(p_prefix text, p_at timestamptz)
RETURNS varchar(15) LANGUAGE plpgsql SET search_path=pg_catalog,smartpermit AS $$
DECLARE v_year integer; v_value integer;
BEGIN
 IF p_prefix NOT IN ('APP','PRM','LIC') OR p_at IS NULL THEN
   RAISE EXCEPTION 'Invalid number allocation request';
 END IF;
 v_year := extract(year FROM p_at AT TIME ZONE 'Africa/Freetown')::integer;
 INSERT INTO smartpermit.number_counters(prefix,number_year,last_value)
 VALUES (p_prefix,v_year,1)
 ON CONFLICT (prefix,number_year) DO UPDATE
 SET last_value=smartpermit.number_counters.last_value+1
 WHERE smartpermit.number_counters.last_value<999999
 RETURNING last_value INTO v_value;
 IF v_value IS NULL THEN RAISE EXCEPTION 'Identifier capacity exhausted'; END IF;
 RETURN p_prefix||'-'||v_year::text||'-'||lpad(v_value::text,6,'0');
END $$;
-- Lock and counter update participate in the caller's transaction.

CREATE FUNCTION smartpermit.license_expiry_bucket(p_expiry timestamptz, p_as_of timestamptz)
RETURNS text LANGUAGE sql IMMUTABLE STRICT AS $$
 SELECT CASE WHEN p_as_of>=p_expiry THEN 'EXPIRED'
             WHEN p_as_of>=p_expiry-interval '30 days' THEN 'RENEWAL_WINDOW'
             ELSE 'ACTIVE' END;
$$;
REVOKE ALL ON FUNCTION smartpermit.next_number(text,timestamptz) FROM PUBLIC;
COMMIT;
