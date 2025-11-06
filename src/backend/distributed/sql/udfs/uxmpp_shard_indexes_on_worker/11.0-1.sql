CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_shard_indexes_on_worker(
     OUT schema_name name,
     OUT index_name name,
     OUT table_type text,
     OUT owner_name name,
     OUT shard_name name)
 RETURNS SETOF record
 LANGUAGE pluxsql
 SET uxmpp.hide_shards_from_app_name_prefixes = ''
 AS $$
BEGIN
  -- this is the query that \di produces, except ux_table_is_visible
  -- is replaced with ux_catalog.relation_is_a_known_shard(c.oid)
  RETURN QUERY
    SELECT n.nspname as "Schema",
      c.relname as "Name",
      CASE c.relkind WHEN 'r' THEN 'table' WHEN 'v' THEN 'view' WHEN 'm' THEN 'materialized view' WHEN 'i' THEN 'index' WHEN 'S' THEN 'sequence' WHEN 's' THEN 'special' WHEN 'f' THEN 'foreign table' WHEN 'p' THEN 'table' END as "Type",
      ux_catalog.ux_get_userbyid(c.relowner) as "Owner",
      c2.relname as "Table"
    FROM ux_catalog.ux_class c
      LEFT JOIN ux_catalog.ux_namespace n ON n.oid = c.relnamespace
      LEFT JOIN ux_catalog.ux_index i ON i.indexrelid = c.oid
      LEFT JOIN ux_catalog.ux_class c2 ON i.indrelid = c2.oid
    WHERE c.relkind IN ('i','')
      AND n.nspname <> 'ux_catalog'
      AND n.nspname <> 'information_schema'
      AND n.nspname !~ '^ux_toast'
      AND ux_catalog.relation_is_a_known_shard(c.oid)
    ORDER BY 1,2;
END;
$$;

CREATE OR REPLACE VIEW ux_catalog.uxmpp_shard_indexes_on_worker AS
	SELECT schema_name as "Schema",
	  index_name as "Name",
	  table_type as "Type",
	  owner_name as "Owner",
	  shard_name as "Table"
	FROM ux_catalog.uxmpp_shard_indexes_on_worker() s;
