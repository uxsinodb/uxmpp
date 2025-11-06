SELECT uxmpp_run_local_command($$SELECT 1; SELECT 1$$);
SELECT uxmpp_run_local_command($$SELECT 1; SELECT 1/0$$);
SELECT uxmpp_run_local_command(NULL);

