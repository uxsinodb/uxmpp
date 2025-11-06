CREATE OR REPLACE FUNCTION ux_catalog.master_dist_placement_cache_invalidate()
    RETURNS trigger
    LANGUAGE C
    AS 'MODULE_PATHNAME', $$master_dist_placement_cache_invalidate$$;
COMMENT ON FUNCTION ux_catalog.master_dist_placement_cache_invalidate()
    IS 'register relcache invalidation for changed rows';
