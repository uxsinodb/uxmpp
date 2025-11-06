-- uxmpp--9.3-1--9.2-4
-- this is an unusual upgrade path, we are doing it because
-- we have accidentally tagged master branch with v9.2-3
-- however master branch was already bumped to v9.3-1
-- with this file, we are undoing the catalog changes that
-- have happened between 9.2-2 to 9.3-1, and making 9.2-4
-- as the release that we can

-- undo the changes for uxmpp_extradata_container that happened on uxmpp 9.3
DROP FUNCTION IF EXISTS ux_catalog.uxmpp_extradata_container(INTERNAL);
CREATE FUNCTION ux_catalog.uxmpp_extradata_container(INTERNAL)
    RETURNS void
    LANGUAGE C
    AS 'MODULE_PATHNAME', $$uxmpp_extradata_container$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_extradata_container(INTERNAL)
    IS 'placeholder function to store additional data in uxdb node trees';

DROP FUNCTION IF EXISTS ux_catalog.update_distributed_table_colocation(regclass, text);
