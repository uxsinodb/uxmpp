CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_update_table_statistics(relation regclass)
	RETURNS VOID
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME', $$uxmpp_update_table_statistics$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_update_table_statistics(regclass)
	IS 'updates shard statistics of the given table';
