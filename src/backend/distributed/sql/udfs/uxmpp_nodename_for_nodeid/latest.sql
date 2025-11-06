CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_nodename_for_nodeid(nodeid integer)
    RETURNS text
    LANGUAGE C STABLE STRICT
    AS 'MODULE_PATHNAME', $$uxmpp_nodename_for_nodeid$$;

COMMENT ON FUNCTION ux_catalog.uxmpp_nodename_for_nodeid(nodeid integer)
    IS 'returns node name for the node with given node id';
