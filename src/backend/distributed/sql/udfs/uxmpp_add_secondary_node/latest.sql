CREATE FUNCTION ux_catalog.uxmpp_add_secondary_node(nodename text,
                                         nodeport integer,
                                         primaryname text,
                                         primaryport integer,
                                         nodecluster name default 'default')
  RETURNS INTEGER
  LANGUAGE C STRICT
  AS 'MODULE_PATHNAME', $$uxmpp_add_secondary_node$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_add_secondary_node(nodename text, nodeport integer,
                                             primaryname text, primaryport integer,
                                             nodecluster name)
  IS 'add a secondary node to the cluster';

REVOKE ALL ON FUNCTION ux_catalog.uxmpp_add_secondary_node(text,int,text,int,name) FROM PUBLIC;
