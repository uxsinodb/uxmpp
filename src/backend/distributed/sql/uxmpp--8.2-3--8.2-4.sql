--  uxmpp--8.2-3--8.2-4

CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_executor_name(executor_type int)
RETURNS text
LANGUAGE C STRICT
AS 'MODULE_PATHNAME', $$uxmpp_executor_name$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_executor_name(int)
IS 'return the name of the external based for the value in uxmpp_stat_statements() output';
