CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_internal_add_shard_metadata(
							relation_id regclass, shard_id bigint,
							storage_type "char", shard_min_value text,
							shard_max_value text
							)
    RETURNS void
    LANGUAGE C
    AS 'MODULE_PATHNAME';
COMMENT ON FUNCTION ux_catalog.uxmpp_internal_add_shard_metadata(regclass, bigint, "char", text, text) IS
    'Inserts into ux_dist_shard with user checks';
