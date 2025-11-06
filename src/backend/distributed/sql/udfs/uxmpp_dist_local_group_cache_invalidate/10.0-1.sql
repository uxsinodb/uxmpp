CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_dist_local_group_cache_invalidate()
    RETURNS trigger
    LANGUAGE C
    AS 'MODULE_PATHNAME', $$uxmpp_dist_local_group_cache_invalidate$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_dist_local_group_cache_invalidate()
    IS 'register node cache invalidation for changed rows';
