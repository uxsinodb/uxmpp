
CREATE OR REPLACE FUNCTION ux_catalog.worker_last_saved_explain_analyze()
    RETURNS TABLE(explain_analyze_output TEXT, execution_duration DOUBLE PRECISION)
    LANGUAGE C STRICT
    AS 'uxmpp';
COMMENT ON FUNCTION ux_catalog.worker_last_saved_explain_analyze() IS
    'Returns the saved explain analyze output for the last run query';
