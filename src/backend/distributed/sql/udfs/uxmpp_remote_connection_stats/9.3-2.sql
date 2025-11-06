CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_remote_connection_stats(
	OUT hostname text,
	OUT port int,
	OUT database_name text,
	OUT connection_count_to_node int)
RETURNS SETOF RECORD
LANGUAGE C STRICT
AS 'MODULE_PATHNAME', $$uxmpp_remote_connection_stats$$;

COMMENT ON FUNCTION ux_catalog.uxmpp_remote_connection_stats(
	OUT hostname text,
	OUT port int,
	OUT database_name text,
	OUT connection_count_to_node int)
     IS 'returns statistics about remote connections';

REVOKE ALL ON FUNCTION ux_catalog.uxmpp_remote_connection_stats(
		OUT hostname text,
		OUT port int,
		OUT database_name text,
		OUT connection_count_to_node int)
FROM PUBLIC;
