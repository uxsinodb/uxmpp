CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_rebalance_start(
        rebalance_strategy name DEFAULT NULL,
        drain_only boolean DEFAULT false,
        shard_transfer_mode uxmpp.shard_transfer_mode default 'auto'
    )
    RETURNS bigint
    AS 'MODULE_PATHNAME'
    LANGUAGE C VOLATILE;
COMMENT ON FUNCTION ux_catalog.uxmpp_rebalance_start(name, boolean, uxmpp.shard_transfer_mode)
    IS 'rebalance the shards in the cluster in the background';
GRANT EXECUTE ON FUNCTION ux_catalog.uxmpp_rebalance_start(name, boolean, uxmpp.shard_transfer_mode) TO PUBLIC;
