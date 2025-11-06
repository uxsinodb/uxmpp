CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_shards_on_worker(
     OUT schema_name name,
     OUT shard_name name,
     OUT table_type text,
     OUT owner_name name)
 RETURNS SETOF record
 LANGUAGE pluxsql
 SET uxmpp.hide_shards_from_app_name_prefixes = ''
 AS $$
BEGIN
  -- this is the query that \d produces, except ux_table_is_visible
  -- is replaced with ux_catalog.relation_is_a_known_shard(c.oid)
  RETURN QUERY
	SELECT n.nspname as "Schema",
	  c.relname as "Name",
	  CASE c.relkind WHEN 'r' THEN 'table' WHEN 'v' THEN 'view' WHEN 'm' THEN 'materialized view' WHEN 'i' THEN 'index' WHEN 'S' THEN 'sequence' WHEN 's' THEN 'special' WHEN 'f' THEN 'foreign table' WHEN 'p' THEN 'table' END as "Type",
	  ux_catalog.ux_get_userbyid(c.relowner) as "Owner"
	FROM ux_catalog.ux_class c
	     LEFT JOIN ux_catalog.ux_namespace n ON n.oid = c.relnamespace
	WHERE c.relkind IN ('r','p','v','m','S','f','')
	      AND n.nspname <> 'ux_catalog'
	      AND n.nspname <> 'information_schema'
	      AND n.nspname !~ '^ux_toast'
  		  AND ux_catalog.relation_is_a_known_shard(c.oid)
	ORDER BY 1,2;
END;
$$;

CREATE OR REPLACE VIEW ux_catalog.uxmpp_shards_on_worker AS
	SELECT schema_name as "Schema",
	  shard_name as "Name",
	  table_type as "Type",
	  owner_name as "Owner"
	FROM ux_catalog.uxmpp_shards_on_worker() s;
