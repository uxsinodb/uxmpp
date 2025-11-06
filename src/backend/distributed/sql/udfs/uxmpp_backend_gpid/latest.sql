CREATE FUNCTION ux_catalog.uxmpp_backend_gpid()
    RETURNS BIGINT
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME',$$uxmpp_backend_gpid$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_backend_gpid()
    IS 'returns gpid of the current backend';

GRANT EXECUTE ON FUNCTION ux_catalog.uxmpp_backend_gpid() TO PUBLIC;
