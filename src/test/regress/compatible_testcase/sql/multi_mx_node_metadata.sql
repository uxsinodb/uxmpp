-- Test creation of mx tables and metadata syncing

SELECT nextval('ux_catalog.ux_dist_placement_placementid_seq') AS last_placement_id
\gset
SELECT nextval('ux_catalog.ux_dist_groupid_seq') AS last_group_id \gset
SELECT nextval('ux_catalog.ux_dist_node_nodeid_seq') AS last_node_id \gset
SELECT nextval('ux_catalog.ux_dist_colocationid_seq') AS last_colocation_id \gset
SELECT nextval('ux_catalog.ux_dist_shardid_seq') AS last_shard_id \gset


SET uxmpp.shard_count TO 8;
SET uxmpp.shard_replication_factor TO 1;

\set VERBOSITY terse

-- Simulates a readonly node by setting default_transaction_read_only.
CREATE FUNCTION MARK_NODE_READONLY(hostname TEXT, port INTEGER, isreadonly BOOLEAN)
    RETURNS TEXT
    LANGUAGE sql
    AS $$
    SELECT master_run_on_worker(ARRAY[hostname], ARRAY[port],
           ARRAY['ALTER SYSTEM SET default_transaction_read_only TO ' || isreadonly::TEXT], false);
    SELECT result FROM
        master_run_on_worker(ARRAY[hostname], ARRAY[port],
                             ARRAY['SELECT ux_reload_conf()'], false);
$$;

CREATE OR REPLACE FUNCTION TRIGGER_METADATA_SYNC()
    RETURNS void
    LANGUAGE C STRICT
    AS 'uxmpp';

CREATE OR REPLACE FUNCTION RAISE_ERROR_IN_METADATA_SYNC()
    RETURNS void
    LANGUAGE C STRICT
    AS 'uxmpp';

CREATE PROCEDURE wait_until_process_count(appname text, target_count int) AS $$
declare
   COUNTer integer := -1;
begin
 while COUNTer != target_count loop
  -- ux_stat_activity is cached at xact level and there is no easy way to clear it.
  -- Look it up in a new connection to get latest updates.
  SELECT result::int into COUNTer FROM
   master_run_on_worker(ARRAY['localhost'], ARRAY[57636], ARRAY[
      'SELECT COUNT(*) FROM ux_stat_activity WHERE application_name = ' || quote_literal(appname) || ';'], false);
  PERFORM UX_SLEEP(0.1);
 end loop;
end$$ LANGUAGE pluxsql;

-- add a node to the cluster
SELECT MASTER_ADD_NODE('localhost', :WORKER_1_PORT) As nodeid_1 \gset
SELECT nodeid, nodename, nodeport, hasmetadata, metadatasynced FROM ux_dist_node;

-- create couple of tables
CREATE TABLE ref_table(a int primary key);
SELECT CREATE_REFERENCE_TABLE('REF_TABLE');

CREATE TABLE dist_table_1(a int primary key, b int references ref_table(a));
SELECT CREATE_DISTRIBUTED_TABLE('DIST_TABLE_1', 'A');

CREATE SEQUENCE sequence;
CREATE TABLE reference_table (a int default nextval('sequence'));
SELECT CREATE_REFERENCE_TABLE('REFERENCE_TABLE');

-- update the node
SELECT 1 FROM MASTER_UPDATE_NODE((SELECT nodeid FROM ux_dist_node),
                                 'localhost', :WORKER_2_PORT);
SELECT nodeid, nodename, nodeport, hasmetadata, metadatasynced FROM ux_dist_node;

-- start syncing metadata to the node
SELECT 1 FROM START_METADATA_SYNC_TO_NODE('localhost', :WORKER_2_PORT);
SELECT nodeid, nodename, nodeport, hasmetadata, metadatasynced FROM ux_dist_node;

--------------------------------------------------------------------------
-- Test that maintenance daemon syncs after MASTER_UPDATE_NODE
--------------------------------------------------------------------------

-- Update the node again. We do this as epeatable read, so we just see the
-- changes by MASTER_UPDATE_NODE(). This is to avoid inconsistent results
-- if the maintenance daemon does the metadata sync too fast.
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ;
SELECT nodeid, nodename, nodeport, hasmetadata, metadatasynced FROM ux_dist_node;
SELECT 1 FROM MASTER_UPDATE_NODE(:NODEID_1, 'localhost', :WORKER_1_PORT);
SELECT nodeid, nodename, nodeport, hasmetadata, metadatasynced FROM ux_dist_node;
END;

-- wait until maintenance daemon does the next metadata sync, and then
-- check if metadata is synced again
SELECT WAIT_UNTIL_METADATA_SYNC(30000);
SELECT nodeid, hasmetadata, metadatasynced FROM ux_dist_node;

SELECT VERIFY_METADATA('localhost', :WORKER_1_PORT);

-- Update the node to a non-existent node. This is to simulate updating to
-- a unwriteable node.
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ;
SELECT nodeid, nodename, nodeport, hasmetadata, metadatasynced FROM ux_dist_node;
SELECT 1 FROM MASTER_UPDATE_NODE(:NODEID_1, 'localhost', 12345);
SELECT nodeid, nodename, nodeport, hasmetadata, metadatasynced FROM ux_dist_node;
END;

-- maintenace daemon metadata sync should fail, because node is still unwriteable.
SELECT WAIT_UNTIL_METADATA_SYNC(30000);
SELECT nodeid, hasmetadata, metadatasynced FROM ux_dist_node;

-- verify that metadata sync daemon has started
SELECT COUNT(*) FROM ux_stat_activity WHERE application_name = 'UXmpp Metadata Sync Daemon';

--
-- terminate maintenance daemon, and verify that we don't spawn multiple
-- metadata sync daemons
--
SELECT UX_TERMINATE_BACKEND(pid) FROM ux_stat_activity WHERE application_name = 'UXmpp Maintenance Daemon';
CALL wait_until_process_count('UXmpp Maintenance Daemon', 1);
select TRIGGER_METADATA_SYNC();
select WAIT_UNTIL_METADATA_SYNC();
SELECT COUNT(*) FROM ux_stat_activity WHERE application_name = 'UXmpp Metadata Sync Daemon';

--
-- cancel metadata sync daemon, and verify that it exits and restarts.
--
select pid as pid_before_cancel from ux_stat_activity where application_name like 'UXmpp Met%' \gset
select UX_CANCEL_BACKEND(pid) from ux_stat_activity where application_name = 'UXmpp Metadata Sync Daemon';
select WAIT_UNTIL_METADATA_SYNC();
select pid as pid_after_cancel from ux_stat_activity where application_name like 'UXmpp Met%' \gset
select :PID_BEFORE_CANCEL != :PID_AFTER_CANCEL AS METADATA_SYNC_RESTARTED;

--
-- cancel metadata sync daemon so it exits and restarts, but at the
-- same time tell maintenanced to trigger a new metadata sync. One
-- of these should exit to avoid multiple metadata syncs.
--
select UX_CANCEL_BACKEND(pid) from ux_stat_activity where application_name = 'UXmpp Metadata Sync Daemon';
select TRIGGER_METADATA_SYNC();
select WAIT_UNTIL_METADATA_SYNC();
-- we assume uxmpp.metadata_sync_retry_interval is 500ms. Change amount we sleep to ceiling + 0.2 if it changes.
select UX_SLEEP(1.2);
SELECT COUNT(*) FROM ux_stat_activity WHERE application_name = 'UXmpp Metadata Sync Daemon';

--
-- error in metadata sync daemon, and verify it exits and restarts.
--
select pid as pid_before_error from ux_stat_activity where application_name like 'UXmpp Met%' \gset
select RAISE_ERROR_IN_METADATA_SYNC();
select WAIT_UNTIL_METADATA_SYNC(30000);
select pid as pid_after_error from ux_stat_activity where application_name like 'UXmpp Met%' \gset
select :PID_BEFORE_ERROR != :PID_AFTER_ERROR AS METADATA_SYNC_RESTARTED;


SELECT TRIGGER_METADATA_SYNC();
SELECT WAIT_UNTIL_METADATA_SYNC(30000);
SELECT COUNT(*) FROM ux_stat_activity WHERE application_name = 'UXmpp Metadata Sync Daemon';

-- update it back to :WORKER_1_PORT, now metadata should be synced
SELECT 1 FROM MASTER_UPDATE_NODE(:NODEID_1, 'localhost', :WORKER_1_PORT);
SELECT WAIT_UNTIL_METADATA_SYNC(30000);
SELECT nodeid, hasmetadata, metadatasynced FROM ux_dist_node;

--------------------------------------------------------------------------
-- Test updating a node when another node is in readonly-mode
--------------------------------------------------------------------------

-- first, add node and sync metadata in the same transaction
CREATE TYPE some_type AS (a int, b int);
CREATE TABLE some_ref_table (a int, b some_type);
SELECT CREATE_REFERENCE_TABLE('some_ref_table');
INSERT INTO some_ref_table (a) SELECT i FROM generate_series(0,10)i;

BEGIN;
	SELECT MASTER_ADD_NODE('localhost', :WORKER_2_PORT) AS nodeid_2 \gset
	SELECT 1 FROM START_METADATA_SYNC_TO_NODE('localhost', :WORKER_2_PORT);

  -- and modifications can be read from any worker in the same transaction
  INSERT INTO some_ref_table (a) SELECT i FROM generate_series(0,10)i;
  SET LOCAL uxmpp.task_assignment_policy TO "round-robin";
  SELECT COUNT(*) FROM some_ref_table;
  SELECT COUNT(*) FROM some_ref_table;
COMMIT;

DROP TABLE some_ref_table;
DROP TYPE some_type;

-- Create a table with shards on both nodes
CREATE TABLE dist_table_2(a int);
SELECT CREATE_DISTRIBUTED_TABLE('DIST_TABLE_2', 'A');
INSERT INTO dist_table_2 SELECT i FROM generate_series(1, 100) i;

SELECT MARK_NODE_READONLY('localhost', :WORKER_2_PORT, TRUE);

-- Now updating the other node will mark worker 2 as not synced.
BEGIN;
SELECT 1 FROM MASTER_UPDATE_NODE(:NODEID_1, 'localhost', 12345);
SELECT nodeid, hasmetadata, metadatasynced FROM ux_dist_node ORDER BY nodeid;
COMMIT;

-- worker_2 is out of sync, so further updates aren't sent to it and
-- we shouldn't see the warnings.
SELECT 1 FROM MASTER_UPDATE_NODE(:NODEID_1, 'localhost', 23456);
SELECT nodeid, hasmetadata, metadatasynced FROM ux_dist_node ORDER BY nodeid;

-- Make the node writeable.
SELECT MARK_NODE_READONLY('localhost', :WORKER_2_PORT, FALSE);
SELECT WAIT_UNTIL_METADATA_SYNC(30000);

-- Mark the node readonly again, so the following MASTER_UPDATE_NODE warns
SELECT MARK_NODE_READONLY('localhost', :WORKER_2_PORT, TRUE);

-- Revert the nodeport of worker 1.
BEGIN;
SELECT 1 FROM MASTER_UPDATE_NODE(:NODEID_1, 'localhost', :WORKER_1_PORT);
SELECT COUNT(*) FROM dist_table_2;
END;

SELECT WAIT_UNTIL_METADATA_SYNC(30000);

-- Make the node writeable.
SELECT MARK_NODE_READONLY('localhost', :WORKER_2_PORT, FALSE);
SELECT WAIT_UNTIL_METADATA_SYNC(30000);

SELECT 1 FROM MASTER_UPDATE_NODE(:NODEID_1, 'localhost', :WORKER_1_PORT);
SELECT VERIFY_METADATA('localhost', :WORKER_1_PORT),
       VERIFY_METADATA('localhost', :WORKER_2_PORT);

--------------------------------------------------------------------------
-- Test that MASTER_UPDATE_NODE rolls back properly
--------------------------------------------------------------------------
BEGIN;
SELECT 1 FROM MASTER_UPDATE_NODE(:NODEID_1, 'localhost', 12345);
ROLLBACK;

SELECT VERIFY_METADATA('localhost', :WORKER_1_PORT),
       VERIFY_METADATA('localhost', :WORKER_2_PORT);

--------------------------------------------------------------------------
-- Test that MASTER_UPDATE_NODE invalidates the plan cache
--------------------------------------------------------------------------

PREPARE foo AS SELECT COUNT(*) FROM dist_table_1 WHERE a = 1;

SET uxmpp.log_remote_commands = ON;
-- trigger caching for prepared statements
EXECUTE foo;
EXECUTE foo;
EXECUTE foo;
EXECUTE foo;
EXECUTE foo;
EXECUTE foo;
EXECUTE foo;

SELECT MASTER_UPDATE_NODE(:NODEID_1, '127.0.0.1', :WORKER_1_PORT);
SELECT WAIT_UNTIL_METADATA_SYNC(30000);

-- make sure the nodename changed.
EXECUTE foo;

SET uxmpp.log_remote_commands TO OFF;

--------------------------------------------------------------------------
-- Test that MASTER_UPDATE_NODE can appear in a prepared transaction.
--------------------------------------------------------------------------
BEGIN;
SELECT 1 FROM MASTER_UPDATE_NODE(:NODEID_1, 'localhost', 12345);
PREPARE TRANSACTION 'tx01';
COMMIT PREPARED 'tx01';

SELECT WAIT_UNTIL_METADATA_SYNC(30000);
SELECT nodeid, hasmetadata, metadatasynced FROM ux_dist_node ORDER BY nodeid;

BEGIN;
SELECT 1 FROM MASTER_UPDATE_NODE(:NODEID_1, 'localhost', :WORKER_1_PORT);
PREPARE TRANSACTION 'tx01';
COMMIT PREPARED 'tx01';

SELECT WAIT_UNTIL_METADATA_SYNC(30000);
SELECT nodeid, hasmetadata, metadatasynced FROM ux_dist_node ORDER BY nodeid;

SELECT VERIFY_METADATA('localhost', :WORKER_1_PORT),
       VERIFY_METADATA('localhost', :WORKER_2_PORT);

--------------------------------------------------------------------------
-- Test that changes in isactive is propagated to the metadata nodes
--------------------------------------------------------------------------
-- Don't drop the reference table so it has shards on the nodes being disabled
DROP TABLE dist_table_1, dist_table_2;

SELECT ux_catalog.UXMPP_DISABLE_NODE('localhost', :WORKER_2_PORT);
SELECT WAIT_UNTIL_METADATA_SYNC(30000);

-- show that node metadata is the same
-- note that we cannot use VERIFY_METADATA here
-- because there are several shards/placements
-- in the metadata that are manually modified on the coordinator
-- not on the worker, and ux_catalog.UXMPP_DISABLE_NODE does
-- not sync the metadata
SELECT result FROM RUN_COMMAND_ON_WORKERS($$SELECT jsonb_agg(row_to_json(row(ux_dist_node.*))) FROM ux_dist_node$$) WHERE nodeport=:WORKER_1_PORT
EXCEPT
SELECT jsonb_agg(row_to_json(row(ux_dist_node.*)))::text FROM ux_dist_node;

SELECT 1 FROM master_activate_node('localhost', :WORKER_2_PORT);
SELECT VERIFY_METADATA('localhost', :WORKER_1_PORT);

------------------------------------------------------------------------------------
-- Test UXMPP_DISABLE_NODE_and_wait() when the node that is being disabled is actually down
------------------------------------------------------------------------------------
SELECT MASTER_UPDATE_NODE(:NODEID_2, 'localhost', 1);
SELECT WAIT_UNTIL_METADATA_SYNC(30000);

-- set metadatasynced so we try porpagating metadata changes
UPDATE ux_dist_node SET metadatasynced = TRUE WHERE nodeid IN (:NODEID_1, :NODEID_2);

-- should not error out, UXMPP_DISABLE_NODE is tolerant for node failures
-- but we should not wait metadata syncing to finish as this node is down
SELECT 1 FROM UXMPP_DISABLE_NODE('localhost', 1, true);

SELECT VERIFY_METADATA('localhost', :WORKER_1_PORT);

SELECT MASTER_UPDATE_NODE(:NODEID_2, 'localhost', :WORKER_2_PORT);
SELECT WAIT_UNTIL_METADATA_SYNC(30000);

SELECT 1 FROM master_activate_node('localhost', :WORKER_2_PORT);
SELECT VERIFY_METADATA('localhost', :WORKER_1_PORT);

------------------------------------------------------------------------------------
-- Test UXMPP_DISABLE_NODE_and_wait() when the other node is down
------------------------------------------------------------------------------------
-- node 1 is down.
SELECT MASTER_UPDATE_NODE(:NODEID_1, 'localhost', 1);
SELECT WAIT_UNTIL_METADATA_SYNC(30000);

-- set metadatasynced so we try porpagating metadata changes
UPDATE ux_dist_node SET metadatasynced = TRUE WHERE nodeid IN (:NODEID_1, :NODEID_2);

-- should not error out, UXMPP_DISABLE_NODE is tolerant for node failures
-- but we should not wait metadata syncing to finish as this node is down
SELECT 1 FROM UXMPP_DISABLE_NODE('localhost', :WORKER_2_PORT);

-- try again after stopping metadata sync
SELECT STOP_METADATA_SYNC_TO_NODE('localhost', 1);
SELECT 1 FROM UXMPP_DISABLE_NODE_and_wait('localhost', :WORKER_2_PORT);

-- bring up node 1
SELECT MASTER_UPDATE_NODE(:NODEID_1, 'localhost', :WORKER_1_PORT);
SELECT WAIT_UNTIL_METADATA_SYNC(30000);

SELECT 1 FROM master_activate_node('localhost', :WORKER_2_PORT);

SELECT VERIFY_METADATA('localhost', :WORKER_1_PORT);

-- verify that metadata sync daemon exits
call wait_until_process_count('UXmpp Metadata Sync Daemon', 0);

-- verify that DROP DATABASE terminates metadata sync
SELECT current_database() DATNAME \gset
CREATE DATABASE DB_TO_DROP;
SELECT RUN_COMMAND_ON_WORKERS('CREATE DATABASE DB_TO_DROP');

\c DB_TO_DROP - - :WORKER_1_PORT
CREATE EXTENSION uxmpp;

\c DB_TO_DROP - - :MASTER_PORT
CREATE EXTENSION uxmpp;
SELECT MASTER_ADD_NODE('localhost', :WORKER_1_PORT);
UPDATE ux_dist_node SET hasmetadata = true;

SELECT MASTER_UPDATE_NODE(nodeid, 'localhost', 12345) FROM ux_dist_node;

SET uxmpp.enable_metadata_sync TO OFF;
CREATE OR REPLACE FUNCTION TRIGGER_METADATA_SYNC()
    RETURNS void
    LANGUAGE C STRICT
    AS 'uxmpp';
RESET uxmpp.enable_metadata_sync;
SELECT TRIGGER_METADATA_SYNC();

\c :DATNAME - - :MASTER_PORT

SELECT DATNAME FROM ux_stat_activity WHERE application_name LIKE '%UXmpp Met%';

DROP DATABASE DB_TO_DROP;

SELECT DATNAME FROM ux_stat_activity WHERE application_name LIKE '%UXmpp Met%';

-- cleanup
DROP SEQUENCE sequence CASCADE;
DROP TABLE ref_table;
DROP TABLE reference_table;
TRUNCATE ux_dist_colocation;
SELECT RUN_COMMAND_ON_WORKERS('TRUNCATE ux_dist_colocation');
SELECT COUNT(*) FROM (SELECT master_remove_node(nodename, nodeport) FROM ux_dist_node) t;
ALTER SEQUENCE ux_catalog.ux_dist_groupid_seq RESTART :LAST_GROUP_ID;
ALTER SEQUENCE ux_catalog.ux_dist_node_nodeid_seq RESTART :LAST_NODE_ID;
ALTER SEQUENCE ux_catalog.ux_dist_colocationid_seq RESTART :LAST_COLOCATION_ID;
ALTER SEQUENCE ux_catalog.ux_dist_placement_placementid_seq RESTART :LAST_PLACEMENT_ID;
ALTER SEQUENCE ux_catalog.ux_dist_shardid_seq RESTART :LAST_SHARD_ID;

RESET uxmpp.shard_count;
RESET uxmpp.shard_replication_factor;
