CREATE FUNCTION ux_catalog.uxmpp_update_shard_statistics(shard_id bigint)
    RETURNS bigint
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME', $$uxmpp_update_shard_statistics$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_update_shard_statistics(bigint)
    IS 'updates shard statistics and returns the updated shard size';
