CREATE FUNCTION ux_catalog.uxmpp_calculate_gpid(nodeid integer,
                                                pid integer)
    RETURNS BIGINT
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME',$$uxmpp_calculate_gpid$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_calculate_gpid(nodeid integer, pid integer)
    IS 'calculate gpid of a backend running on any node';

GRANT EXECUTE ON FUNCTION ux_catalog.uxmpp_calculate_gpid(integer, integer) TO PUBLIC;
