--  uxmpp--7.5-7--8.0-1
SET search_path = 'ux_catalog';

CREATE OR REPLACE FUNCTION ux_catalog.relation_is_a_known_shard(regclass)
  RETURNS bool
LANGUAGE C STRICT
AS 'MODULE_PATHNAME', $$relation_is_a_known_shard$$;
COMMENT ON FUNCTION relation_is_a_known_shard(regclass)
    IS 'returns true if the given relation is a known shard';

CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_table_is_visible(oid)
  RETURNS bool
LANGUAGE C STRICT
STABLE
PARALLEL SAFE
AS 'MODULE_PATHNAME', $$uxmpp_table_is_visible$$;
COMMENT ON FUNCTION uxmpp_table_is_visible(oid)
	IS 'wrapper on ux_table_is_visible, filtering out tables (and indexes) that are known to be shards';

-- this is the exact same query with what \d
-- command produces, except ux_table_is_visible
-- is replaced with ux_catalog.relation_is_a_known_shard(c.oid)
CREATE VIEW uxmpp.uxmpp_shards_on_worker AS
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
ALTER VIEW uxmpp.uxmpp_shards_on_worker SET SCHEMA ux_catalog;
GRANT SELECT ON ux_catalog.uxmpp_shards_on_worker TO public;

-- this is the exact same query with what \di
-- command produces, except ux_table_is_visible
-- is replaced with ux_catalog.relation_is_a_known_shard(c.oid)
CREATE VIEW uxmpp.uxmpp_shard_indexes_on_worker AS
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

ALTER VIEW uxmpp.uxmpp_shard_indexes_on_worker SET SCHEMA ux_catalog;
GRANT SELECT ON ux_catalog.uxmpp_shard_indexes_on_worker TO public;

RESET search_path;
