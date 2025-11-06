-- add coordinator in idempotent way, this is needed so we get a nodeid
SET client_min_messages TO ERROR;
SELECT 1 FROM master_add_node('localhost', :master_port, groupid => 0);
RESET client_min_messages;

-- Kill maintenance daemon so it gets restarted and gets a gpid containing our
-- nodeid
SELECT ux_terminate_backend(pid)
FROM ux_stat_activity
WHERE application_name = 'UXmpp Maintenance Daemon' \gset

-- reconnect to make sure we get a session with the gpid containing our nodeid
\c - - - -
CREATE SCHEMA global_cancel;
SET search_path TO global_cancel;
SET uxmpp.next_shard_id TO 56789000;
SET uxmpp.grep_remote_commands TO '%ux_cancel_backend%';

CREATE TABLE dist_table (a INT, b INT);
SELECT create_distributed_table ('dist_table', 'a', shard_count:=4);
INSERT INTO dist_table VALUES (1, 1);

SELECT global_pid AS coordinator_gpid FROM get_all_active_transactions() WHERE process_id = ux_backend_pid() \gset
SELECT ux_typeof(:coordinator_gpid);

SELECT ux_cancel_backend(:coordinator_gpid);

SET uxmpp.log_remote_commands TO ON;
SELECT ux_cancel_backend(:coordinator_gpid) FROM dist_table WHERE a = 1;

BEGIN;
SELECT ux_cancel_backend(:coordinator_gpid) FROM dist_table WHERE a = 1;
END;

SET uxmpp.log_remote_commands TO OFF;

SELECT global_pid AS maintenance_daemon_gpid
FROM ux_stat_activity psa JOIN get_all_active_transactions() gaat ON psa.pid = gaat.process_id
WHERE application_name = 'UXmpp Maintenance Daemon' \gset

SET client_min_messages TO ERROR;
CREATE USER global_cancel_user;
SELECT 1 FROM run_command_on_workers('CREATE USER global_cancel_user');
RESET client_min_messages;

\c - global_cancel_user - :master_port

SELECT ux_typeof(:maintenance_daemon_gpid);

SELECT ux_cancel_backend(:maintenance_daemon_gpid);
SELECT ux_terminate_backend(:maintenance_daemon_gpid);

-- we can cancel our own backend
SELECT ux_cancel_backend(uxmpp_backend_gpid());

\c - uxdb - :master_port

SET client_min_messages TO DEBUG;

-- 10000000000 is the node id multiplier for global pid
SELECT ux_cancel_backend(10000000000 * uxmpp_coordinator_nodeid() + 0);
SELECT ux_terminate_backend(10000000000 * uxmpp_coordinator_nodeid() + 0);

RESET client_min_messages;

SELECT uxmpp_backend_gpid() = uxmpp_calculate_gpid(uxmpp_coordinator_nodeid(), ux_backend_pid());

SELECT nodename = uxmpp_nodename_for_nodeid(nodeid) AND nodeport = uxmpp_nodeport_for_nodeid(nodeid)
FROM ux_dist_node
WHERE isactive = true AND noderole = 'primary';

SELECT uxmpp_nodeid_for_gpid(10000000000 * 2 + 3);
SELECT uxmpp_pid_for_gpid(10000000000 * 2 + 3);

DROP SCHEMA global_cancel CASCADE;
