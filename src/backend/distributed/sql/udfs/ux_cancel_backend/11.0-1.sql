DROP FUNCTION IF EXISTS ux_catalog.ux_cancel_backend(global_pid bigint) CASCADE;

CREATE OR REPLACE FUNCTION ux_catalog.ux_cancel_backend(global_pid bigint)
    RETURNS BOOL
    LANGUAGE C
AS 'MODULE_PATHNAME', $$uxmpp_cancel_backend$$;

COMMENT ON FUNCTION ux_catalog.ux_cancel_backend(global_pid bigint)
    IS 'cancels a UXmpp query which might be on any node in the UXmpp cluster';
