DROP FUNCTION ux_catalog.master_drain_node;
CREATE FUNCTION ux_catalog.master_drain_node(
    nodename text,
    nodeport integer,
    shard_transfer_mode uxmpp.shard_transfer_mode default 'auto',
    rebalance_strategy name default NULL
  )
  RETURNS VOID
  LANGUAGE C
  AS 'MODULE_PATHNAME', $$master_drain_node$$;
COMMENT ON FUNCTION ux_catalog.master_drain_node(text,int,uxmpp.shard_transfer_mode,name)
  IS 'mark a node to be drained of data and actually drain it as well';

REVOKE ALL ON FUNCTION ux_catalog.master_drain_node(text,int,uxmpp.shard_transfer_mode,name) FROM PUBLIC;
