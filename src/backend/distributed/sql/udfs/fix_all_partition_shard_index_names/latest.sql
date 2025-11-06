CREATE OR REPLACE FUNCTION ux_catalog.fix_all_partition_shard_index_names()
  RETURNS SETOF regclass
  LANGUAGE pluxsql
  AS $$
DECLARE
	dist_partitioned_table_name regclass;
BEGIN
  FOR dist_partitioned_table_name IN SELECT p.logicalrelid
                                     FROM ux_dist_partition p
                                     JOIN ux_class c ON p.logicalrelid = c.oid
                                     WHERE c.relkind = 'p'
		                                 ORDER BY c.relname, c.oid
    LOOP
      EXECUTE ux_catalog.concat('SELECT fix_partition_shard_index_names( ', quote_literal(dist_partitioned_table_name), ' )');
      RETURN NEXT dist_partitioned_table_name;
    END LOOP;
  RETURN;
END;
$$;
COMMENT ON FUNCTION ux_catalog.fix_all_partition_shard_index_names()
  IS 'fix index names on partition shards of all tables';
