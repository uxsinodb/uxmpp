CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_internal_update_placement_metadata(
							shard_id bigint, source_group_id integer,
							target_group_id integer)
    RETURNS void
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME';

COMMENT ON FUNCTION ux_catalog.uxmpp_internal_update_placement_metadata(bigint, integer, integer) IS
    'Updates into ux_dist_placement with user checks';
