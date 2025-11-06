CREATE FUNCTION ux_catalog.uxmpp_total_relation_size(logicalrelid regclass, fail_on_error boolean default true)
    RETURNS bigint
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME', $$uxmpp_total_relation_size$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_total_relation_size(logicalrelid regclass, boolean)
    IS 'get total disk space used by the specified table';
