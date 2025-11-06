CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_internal_add_placement_metadata(
							shard_id bigint, shard_state integer,
							shard_length bigint, group_id integer,
							placement_id bigint)
    RETURNS void
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME';

COMMENT ON FUNCTION ux_catalog.uxmpp_internal_add_placement_metadata(bigint, integer, bigint, integer, bigint) IS
    'Inserts into ux_dist_shard_placement with user checks';
