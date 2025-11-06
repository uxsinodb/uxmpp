CREATE FUNCTION ux_catalog.uxmpp_activate_node(nodename text,
                                               nodeport integer)
    RETURNS INTEGER
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME',$$uxmpp_activate_node$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_activate_node(nodename text, nodeport integer)
    IS 'activate a node which is in the cluster';

REVOKE ALL ON FUNCTION ux_catalog.uxmpp_activate_node(text, integer) FROM PUBLIC;
