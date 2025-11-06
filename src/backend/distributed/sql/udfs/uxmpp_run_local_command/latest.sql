CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_run_local_command(command text)
RETURNS void AS $$
BEGIN
    EXECUTE $1;
END;
$$ LANGUAGE PLUXSQL;
COMMENT ON FUNCTION ux_catalog.uxmpp_run_local_command(text)
    IS 'uxmpp_run_local_command executes the input command';
