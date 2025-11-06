CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_nodeport_for_nodeid(nodeid integer)
    RETURNS integer
    LANGUAGE C STABLE STRICT
    AS 'MODULE_PATHNAME', $$uxmpp_nodeport_for_nodeid$$;

COMMENT ON FUNCTION ux_catalog.uxmpp_nodeport_for_nodeid(nodeid integer)
    IS 'returns node port for the node with given node id';
