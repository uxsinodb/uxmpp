CREATE OR REPLACE PROCEDURE ux_catalog.uxmpp_cleanup_orphaned_shards()
    LANGUAGE C
    AS 'uxmpp', $$uxmpp_cleanup_orphaned_shards$$;
COMMENT ON PROCEDURE ux_catalog.uxmpp_cleanup_orphaned_shards()
    IS 'cleanup orphaned shards';
