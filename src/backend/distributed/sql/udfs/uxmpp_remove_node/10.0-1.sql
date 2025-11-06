CREATE FUNCTION ux_catalog.uxmpp_remove_node(nodename text, nodeport integer)
	RETURNS void
	LANGUAGE C STRICT
	AS 'MODULE_PATHNAME', $$uxmpp_remove_node$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_remove_node(nodename text, nodeport integer)
	IS 'remove node from the cluster';
REVOKE ALL ON FUNCTION ux_catalog.uxmpp_remove_node(text,int) FROM PUBLIC;
