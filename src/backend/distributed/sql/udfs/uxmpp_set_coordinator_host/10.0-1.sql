CREATE FUNCTION ux_catalog.uxmpp_set_coordinator_host(
    host text,
    port integer default current_setting('port')::int,
    node_role noderole default 'primary',
    node_cluster name default 'default')
RETURNS VOID
LANGUAGE C STRICT
AS 'MODULE_PATHNAME', $$uxmpp_set_coordinator_host$$;

COMMENT ON FUNCTION ux_catalog.uxmpp_set_coordinator_host(text,integer,noderole,name)
IS 'set the host and port of the coordinator';

REVOKE ALL ON FUNCTION ux_catalog.uxmpp_set_coordinator_host(text,int,noderole,name) FROM PUBLIC;
