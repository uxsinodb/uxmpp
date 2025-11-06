CREATE OR REPLACE FUNCTION ux_catalog.remove_local_tables_from_metadata()
	RETURNS void
	LANGUAGE C STRICT
	AS 'MODULE_PATHNAME', $$remove_local_tables_from_metadata$$;
COMMENT ON FUNCTION ux_catalog.remove_local_tables_from_metadata()
	IS 'undistribute uxmpp local tables that are not chained with any reference tables via foreign keys';
