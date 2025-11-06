--  uxmpp--8.0-11--8.0-12
SET search_path = 'ux_catalog';

CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_stat_statements(OUT queryid bigint,
												 OUT userid oid,
												 OUT dbid oid,
												 OUT query text,
												 OUT executor bigint,
												 OUT partition_key text,
												 OUT calls bigint)
RETURNS SETOF record
LANGUAGE pluxsql
AS $uxmpp_stat_statements$
BEGIN
 IF EXISTS (
 	SELECT extname FROM ux_extension
 	WHERE extname = 'ux_stat_statements')
 THEN
 	RETURN QUERY SELECT pss.queryid, pss.userid, pss.dbid, pss.query, cqs.executor,
 						cqs.partition_key, cqs.calls
 				 FROM ux_stat_statements(true) pss
 				 	JOIN uxmpp_query_stats() cqs
 				 	USING (queryid, userid, dbid);
 ELSE
    RAISE EXCEPTION 'ux_stat_statements is not installed'
    	USING HINT = 'install ux_stat_statements extension and try again';
 END IF;
END;
$uxmpp_stat_statements$;

RESET search_path;
