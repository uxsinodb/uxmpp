CREATE SCHEMA failure_failover_to_local_execution;
SET search_path TO failure_failover_to_local_execution;
SELECT uxmpp.mitmproxy('conn.allow()');

SET uxmpp.next_shard_id TO 1980000;

-- on UXmpp-mx, we can have
SELECT start_metadata_sync_to_node('localhost', :worker_1_port);
SELECT start_metadata_sync_to_node('localhost', :worker_2_proxy_port);

SET uxmpp.shard_replication_factor TO 1;
CREATE TABLE failover_to_local (key int PRIMARY KEY, value varchar(10));
SELECT create_distributed_table('failover_to_local', 'key');

\c - - - :worker_2_port
SET search_path TO failure_failover_to_local_execution;

-- we don't want any cached connections
SET uxmpp.max_cached_conns_per_worker to 0;
INSERT INTO failover_to_local SELECT i, i::text FROM generate_series(0,20)i;


-- even if the connection establishment fails, UXmpp can
-- failover to local exection
SET uxmpp.node_connection_timeout TO 400;
SELECT uxmpp.mitmproxy('conn.connect_delay(500)');
SET uxmpp.log_local_commands TO ON;
SET client_min_messages TO DEBUG1;
SELECT count(*) FROM failover_to_local;
RESET client_min_messages;
RESET uxmpp.node_connection_timeout;
SELECT uxmpp.mitmproxy('conn.allow()');

-- if the remote query execution fails, UXmpp
-- does not try to fallback to local execution
SELECT key / 0 FROM failover_to_local;

-- if the local execution is disabled, UXmpp does
-- not try to fallback to local execution
SET uxmpp.enable_local_execution TO false;
SET uxmpp.node_connection_timeout TO 400;
SELECT uxmpp.mitmproxy('conn.connect_delay(500)');
SET uxmpp.log_local_commands TO ON;
SELECT count(*) FROM failover_to_local;
RESET uxmpp.node_connection_timeout;
SELECT uxmpp.mitmproxy('conn.allow()');
RESET uxmpp.enable_local_execution;

-- even if we are on a multi-shard command, UXmpp can
-- failover to the local execution if no connection attempts succeed
SELECT uxmpp.mitmproxy('conn.onAuthenticationOk().kill()');
SET uxmpp.log_remote_commands TO ON;
SELECT count(*) FROM failover_to_local;

SELECT uxmpp.mitmproxy('conn.allow()');

\c - - - :master_port
SET client_min_messages TO ERROR;
DROP SCHEMA failure_failover_to_local_execution CASCADE;

