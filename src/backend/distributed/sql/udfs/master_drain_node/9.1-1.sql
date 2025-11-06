CREATE FUNCTION ux_catalog.master_drain_node(
    nodename text,
    nodeport integer,
    shard_transfer_mode uxmpp.shard_transfer_mode default 'auto')
  RETURNS VOID
  LANGUAGE C STRICT
  AS 'MODULE_PATHNAME', $$master_drain_node$$;
COMMENT ON FUNCTION ux_catalog.master_drain_node(text,int,uxmpp.shard_transfer_mode)
  IS 'mark a node to be drained of data and actually drain it as well';

REVOKE ALL ON FUNCTION ux_catalog.master_drain_node(text,int,uxmpp.shard_transfer_mode) FROM PUBLIC;
