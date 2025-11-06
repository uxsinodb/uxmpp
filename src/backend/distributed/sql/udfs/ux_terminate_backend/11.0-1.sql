DROP FUNCTION IF EXISTS ux_catalog.ux_terminate_backend(global_pid bigint, timeout bigint) CASCADE;

CREATE OR REPLACE FUNCTION ux_catalog.ux_terminate_backend(global_pid bigint, timeout bigint DEFAULT 0)
    RETURNS BOOL
    LANGUAGE C
AS 'MODULE_PATHNAME', $$uxmpp_terminate_backend$$;

COMMENT ON FUNCTION ux_catalog.ux_terminate_backend(global_pid bigint, timeout bigint)
    IS 'terminates a UXmpp query which might be on any node in the UXmpp cluster';
