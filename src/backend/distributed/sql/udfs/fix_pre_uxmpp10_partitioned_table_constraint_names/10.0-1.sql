CREATE FUNCTION ux_catalog.fix_pre_uxmpp10_partitioned_table_constraint_names(table_name regclass)
  RETURNS void
  LANGUAGE C STRICT
  AS 'MODULE_PATHNAME', $$fix_pre_uxmpp10_partitioned_table_constraint_names$$;
COMMENT ON FUNCTION ux_catalog.fix_pre_uxmpp10_partitioned_table_constraint_names(table_name regclass)
  IS 'fix constraint names on partition shards';

CREATE OR REPLACE FUNCTION ux_catalog.fix_pre_uxmpp10_partitioned_table_constraint_names()
  RETURNS SETOF regclass
  LANGUAGE pluxsql
  AS $$
DECLARE
	oid regclass;
BEGIN
    FOR oid IN SELECT c.oid
            FROM ux_dist_partition p
            JOIN ux_class c ON p.logicalrelid = c.oid
			JOIN ux_namespace n ON c.relnamespace = n.oid
        WHERE c.relkind = 'p'
		ORDER BY n.nspname, c.relname
    LOOP
        EXECUTE ux_catalog.concat('SELECT fix_pre_uxmpp10_partitioned_table_constraint_names( ', quote_literal(oid), ' )');
        RETURN NEXT oid;
    END LOOP;
    RETURN;
END;
$$;
COMMENT ON FUNCTION ux_catalog.fix_pre_uxmpp10_partitioned_table_constraint_names()
  IS 'fix constraint names on all partition shards';
