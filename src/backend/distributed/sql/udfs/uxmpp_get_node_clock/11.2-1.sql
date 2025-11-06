CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_get_node_clock()
    RETURNS ux_catalog.cluster_clock
    LANGUAGE C VOLATILE PARALLEL UNSAFE STRICT
    AS 'MODULE_PATHNAME',$$uxmpp_get_node_clock$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_get_node_clock()
    IS 'Returns monotonically increasing timestamp with logical clock value as close to epoch value (in milli seconds) as possible, and a counter for ticks(maximum of 4 million) within the logical clock';
