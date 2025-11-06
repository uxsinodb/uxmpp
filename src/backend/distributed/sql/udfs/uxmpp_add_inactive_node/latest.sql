CREATE FUNCTION ux_catalog.uxmpp_add_inactive_node(nodename text,
                                                   nodeport integer,
                                        groupid integer default -1,
                                        noderole noderole default 'primary',
                                        nodecluster name default 'default')
  RETURNS INTEGER
  LANGUAGE C STRICT
  AS 'MODULE_PATHNAME',$$uxmpp_add_inactive_node$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_add_inactive_node(nodename text,nodeport integer,
                                            groupid integer, noderole noderole,
                                            nodecluster name)
  IS 'prepare node by adding it to ux_dist_node';
REVOKE ALL ON FUNCTION ux_catalog.uxmpp_add_inactive_node(text,int,int,noderole,name) FROM PUBLIC;
