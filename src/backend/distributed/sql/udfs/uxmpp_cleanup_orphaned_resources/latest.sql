CREATE OR REPLACE PROCEDURE ux_catalog.uxmpp_cleanup_orphaned_resources()
    LANGUAGE C
    AS 'uxmpp', $$uxmpp_cleanup_orphaned_resources$$;
COMMENT ON PROCEDURE ux_catalog.uxmpp_cleanup_orphaned_resources()
    IS 'cleanup orphaned resources';
