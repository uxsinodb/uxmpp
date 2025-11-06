CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_conninfo_cache_invalidate()
    RETURNS trigger
    LANGUAGE C
    AS 'MODULE_PATHNAME', $$uxmpp_conninfo_cache_invalidate$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_conninfo_cache_invalidate()
    IS 'register relcache invalidation for changed rows';
