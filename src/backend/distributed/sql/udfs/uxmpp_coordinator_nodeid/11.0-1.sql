CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_coordinator_nodeid()
    RETURNS integer
    LANGUAGE C STABLE STRICT
    AS 'MODULE_PATHNAME', $$uxmpp_coordinator_nodeid$$;

COMMENT ON FUNCTION ux_catalog.uxmpp_coordinator_nodeid()
    IS 'returns node id of the coordinator node';
