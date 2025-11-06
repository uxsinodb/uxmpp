CREATE FUNCTION ux_catalog.uxmpp_set_node_property(
    nodename text,
    nodeport integer,
    property text,
    value boolean)
  RETURNS VOID
  LANGUAGE C STRICT
  AS 'MODULE_PATHNAME', 'uxmpp_set_node_property';
COMMENT ON FUNCTION ux_catalog.uxmpp_set_node_property(
    nodename text,
    nodeport integer,
    property text,
    value boolean)
  IS 'set a property of a node in ux_dist_node';

REVOKE ALL ON FUNCTION ux_catalog.uxmpp_set_node_property(
    nodename text,
    nodeport integer,
    property text,
    value boolean)
  FROM PUBLIC;
