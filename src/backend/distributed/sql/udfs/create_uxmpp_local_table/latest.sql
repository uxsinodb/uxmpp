DROP FUNCTION ux_catalog.create_uxmpp_local_table(regclass);
CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_add_local_table_to_metadata(table_name regclass, cascade_via_foreign_keys boolean default false)
	RETURNS void
	LANGUAGE C STRICT
	AS 'MODULE_PATHNAME', $$uxmpp_add_local_table_to_metadata$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_add_local_table_to_metadata(table_name regclass, cascade_via_foreign_keys boolean)
	IS 'create a uxmpp local table';
