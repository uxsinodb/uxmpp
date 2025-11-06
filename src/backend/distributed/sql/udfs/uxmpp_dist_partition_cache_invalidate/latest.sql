CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_dist_partition_cache_invalidate()
    RETURNS trigger
    LANGUAGE C
    AS 'uxmpp', $$uxmpp_dist_partition_cache_invalidate$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_dist_partition_cache_invalidate()
    IS 'register relcache invalidation for changed rows';
