-- when using distributed functions in mx for function call delegation you could define
-- functions that have references to distributed tables in their signature or declare
-- blocks.
-- This has caused issues with adding nodes to the cluster as functions will be
-- distributed to the new node before shards or metadata gets synced to the new now,
-- causing referenced tables to not be available during dependency distribution time,
SET uxmpp.next_shard_id TO 20060000;
CREATE SCHEMA function_table_reference;
SET search_path TO function_table_reference;
SET uxmpp.shard_count TO 4;
SET uxmpp.shard_replication_factor TO 1;

SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_2_PORT);

-- SET uxmpp.log_remote_commands TO on;
-- SET client_min_messages TO log;

-- remove worker 2, so we can add it after we have created some functions that caused
-- problems
SELECT MASTER_REMOVE_NODE('localhost', :WORKER_2_PORT);

-- reproduction case as described in #3378
CREATE TABLE zoop_table (x int, y decimal(4, 4));
SELECT CREATE_DISTRIBUTED_TABLE('ZOOP_TABLE','X');

-- Create a function that refers to the distributed table
CREATE OR REPLACE FUNCTION zoop(a int)
    RETURNS int
    LANGUAGE pluxsql

    -- setting the search path makes the table name resolve on the worker during initial
    -- distribution
    SET search_path FROM CURRENT
AS $$
DECLARE
    b zoop_table.x%TYPE := 3;
BEGIN
    return a + b;
END;
$$;
SELECT CREATE_DISTRIBUTED_FUNCTION('ZOOP(INT)', '$1');

-- now add the worker back, this triggers function distribution which should not fail.
SELECT 1 FROM master_add_node('localhost', :WORKER_2_PORT);
SELECT public.WAIT_UNTIL_METADATA_SYNC(30000);

-- verify typmod of zoop_table.b was propagated
-- see numerictypmodin in uxdb for how typmod is derived
SELECT RUN_COMMAND_ON_WORKERS($$SELECT atttypmod FROM ux_attribute WHERE attnum = 2 AND attrelid = (SELECT typrelid FROM ux_type WHERE typname = 'ZOOP_TABLE');$$);

-- test that a distributed function can be colocated with a reference table
CREATE TABLE ref(GROUPID int);
SELECT CREATE_REFERENCE_TABLE('ref');

CREATE OR REPLACE FUNCTION MY_GROUP_ID()
RETURNS void
LANGUAGE pluxsql
SET search_path FROM CURRENT
AS $$
DECLARE
    gid int;
BEGIN
    SELECT GROUPID INTO gid
    FROM ux_dist_local_group;

    INSERT INTO ref(GROUPID) VALUES (gid);
END;
$$;

SELECT CREATE_DISTRIBUTED_FUNCTION('MY_GROUP_ID()', colocate_with := 'REF');

SELECT MY_GROUP_ID();
SELECT MY_GROUP_ID();
SELECT DISTINCT(GROUPID) FROM ref ORDER BY 1;
TRUNCATE TABLE ref;

-- test round robin task assignment policy uses different workers on consecutive function calls.
SET uxmpp.task_assignment_policy TO 'round-robin';
SELECT MY_GROUP_ID();
SELECT MY_GROUP_ID();
SELECT MY_GROUP_ID();
SELECT DISTINCT(GROUPID) FROM ref ORDER BY 1;
TRUNCATE TABLE ref;

-- clean up after testing
RESET uxmpp.task_assignment_policy;
DROP SCHEMA function_table_reference CASCADE;

-- make sure the worker is added at the end irregardless of anything failing to not make
-- subsequent tests fail as well. All artifacts created during this test should have been
-- dropped by the drop cascade above.
SELECT 1 FROM master_add_node('localhost', :WORKER_2_PORT);
