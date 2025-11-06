-- Test creation of mx tables and metadata syncing

-- Temporarily disable automatic 2PC recovery
ALTER SYSTEM SET uxmpp.recover_2pc_interval TO -1;
SELECT UX_RELOAD_CONF();

-- ux 10 and ux 11 has different error messages for acl checks
-- so catch them and print only one type of error message to prevent
-- multiple output test files
CREATE OR REPLACE FUNCTION raise_failed_aclcheck(query text) RETURNS void AS $$
BEGIN
    EXECUTE query;
    EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE 'must be owner of%' THEN
        RAISE 'must be owner of the object';
    END IF;
END;
$$LANGUAGE pluxsql;

-- get rid of the previously created entries in ux_dist_transaction
-- for the sake of getting consistent results in this test file
TRUNCATE ux_dist_transaction;

CREATE TABLE distributed_mx_table (
    key text primary key,
    value jsonb,
    some_val bigserial
);
CREATE INDEX ON distributed_mx_table USING GIN (value);

SET uxmpp.shard_replication_factor TO 1;

SET uxmpp.shard_count TO 4;

SELECT CREATE_DISTRIBUTED_TABLE('DISTRIBUTED_MX_TABLE', 'KEY');

-- Verify that we've logged commit records
SELECT COUNT(*) FROM ux_dist_transaction;

-- Confirm that the metadata transactions have been committed
SELECT RECOVER_PREPARED_TRANSACTIONS();

-- Verify that the commit records have been removed
SELECT COUNT(*) FROM ux_dist_transaction;

\c - - - :WORKER_1_PORT

SELECT "COLUMN", "TYPE", "MODIFIERS" FROM table_desc WHERE relid='DISTRIBUTED_MX_TABLE'::regclass;
SELECT "COLUMN", "TYPE", "DEFINITION" FROM index_attrs WHERE
    relid = 'DISTRIBUTED_MX_TABLE_PKEY'::regclass;
SELECT "COLUMN", "TYPE", "DEFINITION" FROM index_attrs WHERE
    relid = 'DISTRIBUTED_MX_TABLE_VALUE_IDX'::regclass;

SELECT repmodel FROM ux_dist_partition
WHERE logicalrelid = 'DISTRIBUTED_MX_TABLE'::regclass;

SELECT COUNT(*) FROM ux_dist_shard JOIN ux_dist_shard_placement USING (shardid)
WHERE logicalrelid = 'DISTRIBUTED_MX_TABLE'::regclass;

\c - - - :WORKER_2_PORT

SELECT "COLUMN", "TYPE", "MODIFIERS" FROM table_desc WHERE relid='DISTRIBUTED_MX_TABLE'::regclass;
SELECT "COLUMN", "TYPE", "DEFINITION" FROM index_attrs WHERE
    relid = 'DISTRIBUTED_MX_TABLE_PKEY'::regclass;
SELECT "COLUMN", "TYPE", "DEFINITION" FROM index_attrs WHERE
    relid = 'DISTRIBUTED_MX_TABLE_VALUE_IDX'::regclass;

SELECT repmodel FROM ux_dist_partition
WHERE logicalrelid = 'DISTRIBUTED_MX_TABLE'::regclass;

SELECT COUNT(*) FROM ux_dist_shard JOIN ux_dist_shard_placement USING (shardid)
WHERE logicalrelid = 'DISTRIBUTED_MX_TABLE'::regclass;

-- Create a table and then roll back the transaction
\c - - - :MASTER_PORT
SET uxmpp.shard_replication_factor TO 1;

BEGIN;
CREATE TABLE should_not_exist (
    key text primary key,
    value jsonb
);
SELECT CREATE_DISTRIBUTED_TABLE('SHOULD_NOT_EXIST', 'KEY');
ABORT;

-- Verify that the table does not exist on the worker
\c - - - :WORKER_1_PORT
SELECT COUNT(*) FROM ux_tables WHERE tablename = 'SHOULD_NOT_EXIST';

-- Ensure that we don't allow prepare on a metadata transaction
\c - - - :MASTER_PORT
SET uxmpp.shard_replication_factor TO 1;

BEGIN;
CREATE TABLE should_not_exist (
    key text primary key,
    value jsonb
);
SELECT CREATE_DISTRIBUTED_TABLE('SHOULD_NOT_EXIST', 'KEY');
PREPARE TRANSACTION 'this_should_fail';

-- now show that we can create tables and schemas withing a single transaction
BEGIN;
CREATE SCHEMA IF NOT EXISTS uxmpp_mx_schema_for_xacts;
SET search_path TO uxmpp_mx_schema_for_xacts;
SET uxmpp.shard_replication_factor TO 1;
SET uxmpp.shard_count TO 1;

CREATE TABLE objects_for_xacts (
    id bigint PRIMARY KEY,
    name text NOT NULL
);
SELECT CREATE_DISTRIBUTED_TABLE('OBJECTS_FOR_XACTS', 'ID');

COMMIT;

-- see that the table actually created and distributed
\c - - - :WORKER_1_PORT
SELECT repmodel FROM ux_dist_partition
WHERE logicalrelid = 'UXMPP_MX_SCHEMA_FOR_XACTS.OBJECTS_FOR_XACTS'::regclass;

SELECT COUNT(*) FROM ux_dist_shard JOIN ux_dist_shard_placement USING (shardid)
WHERE logicalrelid = 'UXMPP_MX_SCHEMA_FOR_XACTS.OBJECTS_FOR_XACTS'::regclass;

\c - - - :MASTER_PORT
SET uxmpp.shard_replication_factor TO 1;

-- now show that we can rollback on creating mx table, but shards remain....
BEGIN;
CREATE SCHEMA IF NOT EXISTS uxmpp_mx_schema_for_xacts;
SET search_path TO uxmpp_mx_schema_for_xacts;
SET uxmpp.shard_replication_factor TO 1;
SET uxmpp.shard_count TO 2;

CREATE TABLE objects_for_xacts2 (
    id bigint PRIMARY KEY,
    name text NOT NULL
);
SELECT CREATE_DISTRIBUTED_TABLE('OBJECTS_FOR_XACTS2', 'ID');

ROLLBACK;

-- show that the table not exists on the coordinator
SELECT COUNT(*) FROM ux_tables WHERE tablename = 'OBJECTS_FOR_XACTS2' and schemaname = 'UXMPP_MX_SCHEMA_FOR_XACTS';

\c - - - :WORKER_1_PORT

-- the distributed table not exists on the worker node
SELECT COUNT(*) FROM ux_tables WHERE tablename = 'OBJECTS_FOR_XACTS2' and schemaname = 'UXMPP_MX_SCHEMA_FOR_XACTS';
-- shard also does not exist since we create shards in a transaction
SELECT COUNT(*) FROM ux_tables WHERE tablename LIKE 'OBJECTS_FOR_XACTS2_%' and schemaname = 'UXMPP_MX_SCHEMA_FOR_XACTS';

-- make sure that uxmpp_drop_all_shards does not work from the worker nodes
SELECT uxmpp_drop_all_shards('UXMPP_MX_SCHEMA_FOR_XACTS.OBJECTS_FOR_XACTS'::regclass, 'UXMPP_MX_SCHEMA_FOR_XACTS', 'OBJECTS_FOR_XACTS');

-- Ensure ux_dist_transaction is empty for test
SELECT RECOVER_PREPARED_TRANSACTIONS();

-- Create some "fake" prepared transactions to recover
\c - - - :WORKER_1_PORT

BEGIN;
CREATE TABLE should_abort (value int);
PREPARE TRANSACTION 'UXMPP_0_SHOULD_ABORT';

BEGIN;
CREATE TABLE should_commit (value int);
PREPARE TRANSACTION 'UXMPP_0_SHOULD_COMMIT';

BEGIN;
CREATE TABLE should_be_sorted_into_middle (value int);
PREPARE TRANSACTION 'UXMPP_0_SHOULD_BE_SORTED_INTO_MIDDLE';

\c - - - :MASTER_PORT
-- Add "fake" ux_dist_transaction records and run recovery
SELECT groupid AS worker_1_group FROM ux_dist_node WHERE nodeport = :WORKER_1_PORT \gset
INSERT INTO ux_dist_transaction VALUES (:WORKER_1_GROUP, 'UXMPP_0_SHOULD_COMMIT');
INSERT INTO ux_dist_transaction VALUES (:WORKER_1_GROUP, 'UXMPP_0_SHOULD_BE_FORGOTTEN');

SELECT RECOVER_PREPARED_TRANSACTIONS();
SELECT COUNT(*) FROM ux_dist_transaction;

-- Confirm that transactions were correctly rolled forward
\c - - - :WORKER_1_PORT
SELECT COUNT(*) FROM ux_tables WHERE tablename = 'SHOULD_ABORT';
SELECT COUNT(*) FROM ux_tables WHERE tablename = 'SHOULD_COMMIT';

\c - - - :MASTER_PORT

CREATE USER NO_ACCESS_MX;

SET ROLE NO_ACCESS_MX;

SELECT raise_failed_aclcheck($$
    DROP TABLE distributed_mx_table;
$$);

SELECT raise_failed_aclcheck($$
    SELECT master_remove_distributed_table_metadata_from_workers('DISTRIBUTED_MX_TABLE'::regclass, 'public', 'DISTRIBUTED_MX_TABLE');
 $$);

SELECT raise_failed_aclcheck($$
    SELECT uxmpp_drop_all_shards('DISTRIBUTED_MX_TABLE'::regclass, 'public', 'DISTRIBUTED_MX_TABLE');
$$);
SELECT raise_failed_aclcheck($$
    SELECT master_remove_partition_metadata('DISTRIBUTED_MX_TABLE'::regclass, 'public', 'DISTRIBUTED_MX_TABLE');
$$);

-- make sure that we can drop unrelated tables/sequences
CREATE TABLE unrelated_table(key serial);
DROP TABLE unrelated_table;

\c - UXDB - :MASTER_PORT

-- finally make sure that the sequence remains
SELECT "COLUMN", "TYPE", "MODIFIERS" FROM table_desc WHERE relid='DISTRIBUTED_MX_TABLE'::regclass;

\c - NO_ACCESS_MX - :WORKER_1_PORT

SELECT raise_failed_aclcheck($$
    DROP TABLE distributed_mx_table;
$$);

SELECT raise_failed_aclcheck($$
    SELECT master_remove_distributed_table_metadata_from_workers('DISTRIBUTED_MX_TABLE'::regclass, 'public', 'DISTRIBUTED_MX_TABLE');
 $$);

SELECT raise_failed_aclcheck($$
    SELECT master_drop_sequences(ARRAY['public.distributed_mx_table_some_val_seq']);
$$);

SELECT uxmpp_drop_all_shards('DISTRIBUTED_MX_TABLE'::regclass, 'public', 'DISTRIBUTED_MX_TABLE');
SELECT master_remove_partition_metadata('DISTRIBUTED_MX_TABLE'::regclass, 'public', 'DISTRIBUTED_MX_TABLE');

-- make sure that we can drop unrelated tables/sequences
CREATE TABLE unrelated_table(key serial);
DROP TABLE unrelated_table;

\c - UXDB - :WORKER_1_PORT

-- finally make sure that the sequence remains
SELECT "COLUMN", "TYPE", "MODIFIERS" FROM table_desc WHERE relid='DISTRIBUTED_MX_TABLE'::regclass;

-- Resume ordinary recovery
\c - UXDB - :MASTER_PORT
ALTER SYSTEM RESET uxmpp.recover_2pc_interval;
SELECT UX_RELOAD_CONF();
