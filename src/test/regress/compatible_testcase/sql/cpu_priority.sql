CREATE SCHEMA cpu_priority;
SET search_path TO cpu_priority;
SET uxmpp.shard_count TO 4;
SET uxmpp.shard_replication_factor TO 1;
SET uxmpp.next_shard_id TO 11568900;

SELECT nodeid AS WORKER_1_NODE FROM ux_dist_node WHERE nodeport=:WORKER_1_PORT \gset
SELECT nodeid AS WORKER_2_NODE FROM ux_dist_node WHERE nodeport=:WORKER_2_PORT \gset

-- This test depends on the fact that CI and dev machines don't have their
-- resource limits configured in a way that allows raising CPU priority. This
-- still tries to test as much functionality as possible by expecting certain
-- error messages to appear, but it's not the environment production is
-- supposed to be running as.

CREATE USER cpu_priority_user1;
CREATE USER cpu_priority_user2;
CREATE USER cpu_priority_user3;
CREATE USER cpu_priority_user_background;
GRANT ALL ON SCHEMA cpu_priority to cpu_priority_user1;
GRANT ALL ON SCHEMA cpu_priority to cpu_priority_user2;
GRANT ALL ON SCHEMA cpu_priority to cpu_priority_user3;
GRANT ALL ON SCHEMA cpu_priority to cpu_priority_user_background;

CREATE TABLE t1(a int);
CREATE TABLE t2(a int);
CREATE TABLE t3(a int);
CREATE TABLE t4(a int);
SELECT create_distributed_table('t1', 'A');
SELECT create_distributed_table('t2', 'A');
SELECT create_distributed_table('t3', 'A');
SELECT create_distributed_table('t4', 'A');
INSERT INTO t1 SELECT generate_series(1, 100);
INSERT INTO t2 SELECT generate_series(1, 100);
INSERT INTO t3 SELECT generate_series(1, 100);
INSERT INTO t4 SELECT generate_series(1, 100);

ALTER TABLE t1 OWNER TO cpu_priority_user1;
ALTER TABLE t2 OWNER TO cpu_priority_user2;
ALTER TABLE t3 OWNER TO cpu_priority_user3;

-- gives a warning because this is not allowed
SET uxmpp.cpu_priority = -20;
-- no-op should be allowed
SET uxmpp.cpu_priority = 0;
-- lowering should be allowed
SET uxmpp.cpu_priority = 1;
-- resetting should be allowed, but warn;
RESET uxmpp.cpu_priority;

SET uxmpp.propagate_set_commands = local;
BEGIN;
    SET LOCAL uxmpp.cpu_priority = 10;
    SELECT count(*) FROM t1;
    -- warning is expected here because raising isn't allowed by the OS
COMMIT;

-- reconnect to get a new backend to reset our priority
\c - - - -
SET search_path TO cpu_priority;

-- Make sure shard moves use uxmpp.cpu_priority_for_logical_replication_senders
-- in their CREATE SUBSCRIPTION commands.
SET uxmpp.log_remote_commands TO ON;
SET uxmpp.grep_remote_commands = '%CREATE SUBSCRIPTION%';
-- We disable binary protocol, so we have consistent output between UX13 and
-- UX14, beacuse UX13 doesn't support binary logical replication.
SET uxmpp.enable_binary_protocol = false;
SELECT master_move_shard_placement(11568900, 'localhost', :WORKER_1_PORT, 'localhost', :WORKER_2_PORT, 'FORCE_LOGICAL');
SET uxmpp.cpu_priority_for_logical_replication_senders = 15;
SELECT master_move_shard_placement(11568900, 'localhost', :WORKER_2_PORT, 'localhost', :WORKER_1_PORT, 'FORCE_LOGICAL');
SET uxmpp.max_high_priority_background_processes = 3;
SELECT master_move_shard_placement(11568900, 'localhost', :WORKER_1_PORT, 'localhost', :WORKER_2_PORT, 'FORCE_LOGICAL');
SELECT public.wait_for_resource_cleanup();

-- Make sure shard splits use uxmpp.cpu_priority_for_logical_replication_senders
-- in their CREATE SUBSCRIPTION commands.
SELECT ux_catalog.uxmpp_split_shard_by_split_points(
    11568900,
    ARRAY['-1500000000'],
    ARRAY[:WORKER_1_NODE, :WORKER_2_NODE],
    'FORCE_LOGICAL');

ALTER USER cpu_priority_user_background SET uxmpp.cpu_priority = 5;

\c - CPU_PRIORITY_USER_BACKGROUND - -

show uxmpp.cpu_priority;
show uxmpp.cpu_priority_for_logical_replication_senders;
show uxmpp.max_high_priority_background_processes;
-- not alowed to change any of the settings related to CPU priority
SET uxmpp.cpu_priority = 4;
SET uxmpp.cpu_priority = 6;
SET uxmpp.cpu_priority_for_logical_replication_senders = 15;
SET uxmpp.max_high_priority_background_processes = 3;


\c - UXDB - -
SET search_path TO cpu_priority;

SET client_min_messages TO WARNING;
DROP SCHEMA cpu_priority CASCADE;
DROP USER cpu_priority_user1;
DROP USER cpu_priority_user2;
DROP USER cpu_priority_user3;
DROP USER cpu_priority_user_background;
