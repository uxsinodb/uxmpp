CREATE FUNCTION ux_catalog.uxmpp_unmark_object_distributed(classid oid, objid oid, objsubid int)
    RETURNS void
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME', $$uxmpp_unmark_object_distributed$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_unmark_object_distributed(classid oid, objid oid, objsubid int)
    IS 'remove an object address from uxmpp.ux_dist_object once the object has been deleted';
