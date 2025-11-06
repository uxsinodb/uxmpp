CREATE FUNCTION ux_catalog.uxmpp_check_connection_to_node (
    nodename text,
    nodeport integer DEFAULT 52025)
    RETURNS bool
    LANGUAGE C
    STRICT
    AS 'MODULE_PATHNAME', $$uxmpp_check_connection_to_node$$;

COMMENT ON FUNCTION ux_catalog.uxmpp_check_connection_to_node (
    nodename text, nodeport integer)
    IS 'checks connection to another node';
