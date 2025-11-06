CREATE SCHEMA run_command_on_all_nodes;
SET search_path TO run_command_on_all_nodes;

-- check coordinator isn't in metadata
SELECT count(*) != 0 AS "Coordinator is in Metadata"
FROM ux_dist_node
WHERE groupid IN (
    SELECT groupid FROM ux_dist_local_group
);

-- run a simple select query and check it also runs in coordinator
SELECT nodeid NOT IN (SELECT nodeid FROM ux_dist_node) AS "Is Coordinator", success, result FROM run_command_on_all_nodes('SELECT 1') ORDER BY 1;

-- check that when coordinator is not in metadata and run_command_on_all_nodes is called from
-- a worker node, command is not run on the coordinator
\c - - - :WORKER_1_PORT
SELECT nodeid NOT IN (SELECT nodeid FROM ux_dist_node) AS "Is Coordinator", success, result FROM run_command_on_all_nodes('SELECT 1') ORDER BY 1;

\c - - - :MASTER_PORT

-- create a table
SELECT result FROM run_command_on_all_nodes('CREATE TABLE run_command_on_all_nodes.tbl (a INT)');

SELECT tablename FROM ux_tables WHERE schemaname = 'RUN_COMMAND_ON_ALL_NODES';

\c - - - :WORKER_1_PORT
SELECT tablename FROM ux_tables WHERE schemaname = 'RUN_COMMAND_ON_ALL_NODES';

\c - - - :MASTER_PORT
SET search_path TO run_command_on_all_nodes;

SELECT result FROM run_command_on_all_nodes('SELECT tablename FROM ux_tables WHERE schemaname = ''RUN_COMMAND_ON_ALL_NODES'';');

CREATE TABLE test (x int, y int);
SELECT create_distributed_table('TEST','X');

-- break a node and check messages
BEGIN;
SELECT nodeid AS worker_1_nodeid FROM ux_dist_node WHERE nodeport = :WORKER_1_PORT \gset
UPDATE ux_dist_node SET nodeport = 0 WHERE nodeid = :WORKER_1_NODEID;

SELECT nodeid = :WORKER_1_NODEID AS "Is Worker 1", success, result FROM run_command_on_all_nodes('SELECT 1') ORDER BY 1;
SELECT nodeid = :WORKER_1_NODEID AS "Is Worker 1", success, result FROM run_command_on_all_nodes('SELECT 1', give_warning_for_connection_errors:=true) ORDER BY 1;

ROLLBACK;

-- break connection to localhost
BEGIN;
UPDATE ux_dist_node SET nodeport = 0 WHERE groupid = 0;

SELECT success, result
FROM run_command_on_coordinator('SELECT inet_server_port()') ORDER BY 1;

SELECT success, result
FROM run_command_on_coordinator('SELECT inet_server_port()', give_warning_for_connection_errors:=true) ORDER BY 1;

ROLLBACK;

-- we cannot use run_command_on_coordinator from workers if coordinator is not in the metadata
SELECT success, result FROM run_command_on_all_nodes($$select result from run_command_on_coordinator('select inet_server_port()')$$);

-- we can use run_command_on_coordinator from any node if the coordinator is in the metadata
SELECT uxmpp_set_coordinator_host('localhost');
SELECT success, result FROM run_command_on_all_nodes($$select result from run_command_on_coordinator('select inet_server_port()')$$);
SELECT success, result FROM run_command_on_all_nodes($$select result from run_command_on_coordinator('select count(*) from RUN_COMMAND_ON_ALL_NODES.TEST')$$);
\c - - - :WORKER_1_PORT
-- poor man's DDL from worker
select result from run_command_on_coordinator($$create index on run_command_on_all_nodes.test (x)$$);
\c - - - :MASTER_PORT
-- remove coordinator from metadata to restore pre-test situation
SELECT uxmpp_remove_node(nodename, nodeport) FROM ux_dist_node WHERE groupid = 0;

-- check that we fail when ux_dist_node is empty
BEGIN;
DELETE FROM ux_dist_node;
SELECT success, result FROM run_command_on_coordinator('select inet_server_port()');
ROLLBACK;

-- check that we can do distributed queries from worker nodes
SELECT success, result FROM run_command_on_all_nodes($$insert into run_command_on_all_nodes.test values (1,2)$$, true);
SELECT success, result FROM run_command_on_all_nodes($$insert into run_command_on_all_nodes.test values (1,2)$$, false);
SELECT success, result FROM run_command_on_all_nodes($$select count(*) from run_command_on_all_nodes.test$$);

-- ddl commands are only allowed from the coordinator
SELECT success, result FROM run_command_on_all_nodes($$create index on run_command_on_all_nodes.test (x)$$);

DROP SCHEMA run_command_on_all_nodes CASCADE;
