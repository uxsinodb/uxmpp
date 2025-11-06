CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_split_shard_by_split_points(
    shard_id bigint,
    split_points text[],
    -- A 'nodeId' is a uint32 in UXMPP [1, 4294967296] but uxdb does not have unsigned type support.
    -- Use integer (consistent with other previously defined UDFs that take nodeId as integer) as for all practical purposes it is big enough.
    node_ids integer[],
    -- Three modes to be implemented: block_writes, force_logical and auto.
    -- The default mode is auto.
    shard_transfer_mode uxmpp.shard_transfer_mode default 'auto')
RETURNS void
LANGUAGE C STRICT
AS 'MODULE_PATHNAME', $$uxmpp_split_shard_by_split_points$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_split_shard_by_split_points(shard_id bigint, split_points text[], nodeIds integer[], uxmpp.shard_transfer_mode)
    IS 'split a shard using split mode.';
