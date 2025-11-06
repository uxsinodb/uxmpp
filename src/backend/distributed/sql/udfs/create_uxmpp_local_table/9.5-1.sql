CREATE OR REPLACE FUNCTION ux_catalog.create_uxmpp_local_table(table_name regclass)
	RETURNS void
	LANGUAGE C STRICT
	AS 'MODULE_PATHNAME', $$create_uxmpp_local_table$$;
COMMENT ON FUNCTION ux_catalog.create_uxmpp_local_table(table_name regclass)
	IS 'create a uxmpp local table';
