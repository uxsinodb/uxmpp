CREATE FUNCTION ux_catalog.uxmpp_update_table_statistics(relation regclass)
RETURNS VOID AS $$
DECLARE
	colocated_tables regclass[];
BEGIN
	SELECT get_colocated_table_array(relation) INTO colocated_tables;

	PERFORM
		master_update_shard_statistics(shardid)
	FROM
		ux_dist_shard
	WHERE
		logicalrelid = ANY (colocated_tables);
END;
$$ LANGUAGE 'pluxsql';
COMMENT ON FUNCTION ux_catalog.uxmpp_update_table_statistics(regclass)
	IS 'updates shard statistics of the given table and its colocated tables';
