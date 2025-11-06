DROP FUNCTION IF EXISTS ux_catalog.worker_drop_sequence_dependency(table_name text);

CREATE OR REPLACE FUNCTION ux_catalog.worker_drop_sequence_dependency(table_name text)
    RETURNS VOID
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME', $$worker_drop_sequence_dependency$$;
COMMENT ON FUNCTION ux_catalog.worker_drop_sequence_dependency(table_name text)
    IS 'drop the UXmpp tables sequence dependency';
