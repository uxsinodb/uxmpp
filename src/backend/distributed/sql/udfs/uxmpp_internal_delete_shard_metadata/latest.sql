CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_internal_delete_shard_metadata(shard_id bigint)
    RETURNS void
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME';
COMMENT ON FUNCTION ux_catalog.uxmpp_internal_delete_shard_metadata(bigint) IS
    'Deletes rows from ux_dist_shard and ux_dist_shard_placement with user checks';

