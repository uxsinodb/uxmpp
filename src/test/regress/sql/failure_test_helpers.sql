-- By default UXmpp makes lots of connections in the background which fill up the log
-- By tweaking these settings you can make sure you only capture packets related to what
--   you're doing
ALTER SYSTEM SET uxmpp.distributed_deadlock_detection_factor TO -1;
ALTER SYSTEM SET uxmpp.recover_2pc_interval TO -1;
ALTER SYSTEM set uxmpp.enable_statistics_collection TO false;
SELECT ux_reload_conf();

-- Add some helper functions for sending commands to mitmproxy

CREATE FUNCTION uxmpp.mitmproxy(text) RETURNS TABLE(result text) AS $$
DECLARE
  command ALIAS FOR $1;
BEGIN
  CREATE TEMPORARY TABLE mitmproxy_command (command text) ON COMMIT DROP;
  CREATE TEMPORARY TABLE mitmproxy_result (res text) ON COMMIT DROP;

  INSERT INTO mitmproxy_command VALUES (command);

  EXECUTE format('COPY mitmproxy_command TO %L', current_setting('uxmpp.mitmfifo'));
  EXECUTE format('COPY mitmproxy_result FROM %L', current_setting('uxmpp.mitmfifo'));

  RETURN QUERY SELECT * FROM mitmproxy_result;
END;
$$ LANGUAGE pluxsql;

CREATE FUNCTION uxmpp.clear_network_traffic() RETURNS void AS $$
BEGIN
  PERFORM uxmpp.mitmproxy('recorder.reset()');
  RETURN; -- return void
END;
$$ LANGUAGE pluxsql;

CREATE FUNCTION uxmpp.dump_network_traffic()
RETURNS TABLE(conn int, source text, message text) AS $$
BEGIN
  CREATE TEMPORARY TABLE mitmproxy_command (command text) ON COMMIT DROP;
  CREATE TEMPORARY TABLE mitmproxy_result (
    conn int, source text, message text
  ) ON COMMIT DROP;

  INSERT INTO mitmproxy_command VALUES ('recorder.dump()');

  EXECUTE format('COPY mitmproxy_command TO %L', current_setting('uxmpp.mitmfifo'));
  EXECUTE format('COPY mitmproxy_result FROM %L', current_setting('uxmpp.mitmfifo'));

  RETURN QUERY SELECT * FROM mitmproxy_result;
END;
$$ LANGUAGE pluxsql;

\c - - - :worker_2_port

-- Add some helper functions for sending commands to mitmproxy

CREATE FUNCTION uxmpp.mitmproxy(text) RETURNS TABLE(result text) AS $$
DECLARE
  command ALIAS FOR $1;
BEGIN
  CREATE TEMPORARY TABLE mitmproxy_command (command text) ON COMMIT DROP;
  CREATE TEMPORARY TABLE mitmproxy_result (res text) ON COMMIT DROP;

  INSERT INTO mitmproxy_command VALUES (command);

  EXECUTE format('COPY mitmproxy_command TO %L', current_setting('uxmpp.mitmfifo'));
  EXECUTE format('COPY mitmproxy_result FROM %L', current_setting('uxmpp.mitmfifo'));

  RETURN QUERY SELECT * FROM mitmproxy_result;
END;
$$ LANGUAGE pluxsql;

CREATE FUNCTION uxmpp.clear_network_traffic() RETURNS void AS $$
BEGIN
  PERFORM uxmpp.mitmproxy('recorder.reset()');
  RETURN; -- return void
END;
$$ LANGUAGE pluxsql;

CREATE FUNCTION uxmpp.dump_network_traffic()
RETURNS TABLE(conn int, source text, message text) AS $$
BEGIN
  CREATE TEMPORARY TABLE mitmproxy_command (command text) ON COMMIT DROP;
  CREATE TEMPORARY TABLE mitmproxy_result (
    conn int, source text, message text
  ) ON COMMIT DROP;

  INSERT INTO mitmproxy_command VALUES ('recorder.dump()');

  EXECUTE format('COPY mitmproxy_command TO %L', current_setting('uxmpp.mitmfifo'));
  EXECUTE format('COPY mitmproxy_result FROM %L', current_setting('uxmpp.mitmfifo'));

  RETURN QUERY SELECT * FROM mitmproxy_result;
END;
$$ LANGUAGE pluxsql;
