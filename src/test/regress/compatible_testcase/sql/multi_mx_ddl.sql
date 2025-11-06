-- Tests related to distributed DDL commands on mx cluster
SELECT * FROM mx_ddl_table ORDER BY key;

-- CREATE INDEX
CREATE INDEX ddl_test_index ON mx_ddl_table(value);

CREATE INDEX CONCURRENTLY ddl_test_concurrent_index ON mx_ddl_table(value);

-- ADD COLUMN
ALTER TABLE mx_ddl_table ADD COLUMN version INTEGER;

-- SET DEFAULT
ALTER TABLE mx_ddl_table ALTER COLUMN version SET DEFAULT 1;

UPDATE mx_ddl_table SET version=0.1 WHERE version IS NULL;

-- SET NOT NULL
ALTER TABLE mx_ddl_table ALTER COLUMN version SET NOT NULL;

-- See that the changes are applied on coordinator, worker tables and shards
SELECT "COLUMN", "TYPE", "MODIFIERS" FROM TABLE_DESC WHERE RELID='MX_DDL_TABLE'::REGCLASS;
SELECT "RELNAME", "COLUMN", "TYPE", "DEFINITION" FROM INDEX_ATTRS WHERE
    RELNAME LIKE 'DDL_TEST%_INDEX';

\c - - - :WORKER_1_PORT

-- make sure we don't break the following tests by hiding the shard names
SET uxmpp.override_table_visibility TO FALSE;

SELECT "COLUMN", "TYPE", "MODIFIERS" FROM TABLE_DESC WHERE RELID='MX_DDL_TABLE'::REGCLASS;
SELECT "RELNAME", "COLUMN", "TYPE", "DEFINITION" FROM INDEX_ATTRS WHERE
    RELNAME LIKE 'DDL_TEST%_INDEX';
SELECT "COLUMN", "TYPE", "MODIFIERS" FROM TABLE_DESC WHERE RELID='MX_DDL_TABLE_1220088'::regclass;
SELECT "RELNAME", "COLUMN", "TYPE", "DEFINITION" FROM INDEX_ATTRS WHERE
    RELNAME LIKE 'DDL_TEST%_INDEX_1220088';

\c - - - :WORKER_2_PORT

-- make sure we don't break the following tests by hiding the shard names
SET uxmpp.override_table_visibility TO FALSE;

SELECT "COLUMN", "TYPE", "MODIFIERS" FROM TABLE_DESC WHERE RELID='MX_DDL_TABLE'::REGCLASS;
SELECT "RELNAME", "COLUMN", "TYPE", "DEFINITION" FROM INDEX_ATTRS WHERE
    RELNAME LIKE 'DDL_TEST%_INDEX';
SELECT "COLUMN", "TYPE", "MODIFIERS" FROM TABLE_DESC WHERE RELID='MX_DDL_TABLE_1220089'::regclass;
SELECT "RELNAME", "COLUMN", "TYPE", "DEFINITION" FROM INDEX_ATTRS WHERE
    RELNAME LIKE 'DDL_TEST%_INDEX_1220089';

INSERT INTO mx_ddl_table VALUES (37, 78, 2);
INSERT INTO mx_ddl_table VALUES (38, 78);

-- Switch to the coordinator
\c - - - :MASTER_PORT


-- SET DATA TYPE
ALTER TABLE mx_ddl_table ALTER COLUMN version SET DATA TYPE double precision;

INSERT INTO mx_ddl_table VALUES (78, 83, 2.1);

\c - - - :WORKER_1_PORT
SELECT * FROM mx_ddl_table ORDER BY key;

-- Switch to the coordinator
\c - - - :MASTER_PORT

-- DROP INDEX
DROP INDEX ddl_test_index;

DROP INDEX CONCURRENTLY ddl_test_concurrent_index;

-- DROP DEFAULT
ALTER TABLE mx_ddl_table ALTER COLUMN version DROP DEFAULT;

-- DROP NOT NULL
ALTER TABLE mx_ddl_table ALTER COLUMN version DROP NOT NULL;

-- DROP COLUMN
ALTER TABLE mx_ddl_table DROP COLUMN version;


-- See that the changes are applied on coordinator, worker tables and shards
SELECT "COLUMN", "TYPE", "MODIFIERS" FROM TABLE_DESC WHERE RELID='MX_DDL_TABLE'::REGCLASS;
\di ddl_test*_index

\c - - - :WORKER_1_PORT

SELECT "COLUMN", "TYPE", "MODIFIERS" FROM TABLE_DESC WHERE RELID='MX_DDL_TABLE'::REGCLASS;
\di ddl_test*_index
SELECT "COLUMN", "TYPE", "MODIFIERS" FROM TABLE_DESC WHERE RELID='MX_DDL_TABLE_1220088'::regclass;
\di ddl_test*_index_1220088

\c - - - :WORKER_2_PORT

SELECT "COLUMN", "TYPE", "MODIFIERS" FROM TABLE_DESC WHERE RELID='MX_DDL_TABLE'::REGCLASS;
\di ddl_test*_index
SELECT "COLUMN", "TYPE", "MODIFIERS" FROM TABLE_DESC WHERE RELID='MX_DDL_TABLE_1220089'::regclass;
\di ddl_test*_index_1220089

-- Show that DDL commands are done within a two-phase commit transaction
\c - - - :MASTER_PORT

CREATE INDEX ddl_test_index ON mx_ddl_table(value);

DROP INDEX ddl_test_index;

-- show that sequences owned by mx tables result in unique values
SET uxmpp.shard_replication_factor TO 1;
SET uxmpp.shard_count TO 4;
CREATE TABLE mx_sequence(key INT, value BIGSERIAL);
SELECT CREATE_DISTRIBUTED_TABLE('MX_SEQUENCE', 'KEY');

\c - - - :WORKER_1_PORT

SELECT last_value AS worker_1_lastval FROM mx_sequence_value_seq \gset

\c - - - :WORKER_2_PORT

SELECT last_value AS worker_2_lastval FROM mx_sequence_value_seq \gset

\c - - - :MASTER_PORT

-- don't look at the actual values because they rely on the groupids of the nodes
-- which can change depending on the tests which have run before this one
SELECT :WORKER_1_LASTVAL = :WORKER_2_LASTVAL;

-- the type of sequences can't be changed
ALTER TABLE mx_sequence ALTER value TYPE BIGINT;
ALTER TABLE mx_sequence ALTER value TYPE INT;

-- test distributed tables owned by extension
CREATE TABLE seg_test (x int);
INSERT INTO seg_test VALUES (42);

-- pretend this table belongs to an extension
CREATE EXTENSION seg;
ALTER EXTENSION seg ADD TABLE seg_test;

\c - - - :WORKER_1_PORT

-- pretend the extension created the table on the worker as well
CREATE TABLE seg_test (x int);
ALTER EXTENSION seg ADD TABLE seg_test;

\c - - - :WORKER_2_PORT

-- pretend the extension created the table on the worker as well
CREATE TABLE seg_test (x int);
ALTER EXTENSION seg ADD TABLE seg_test;

\c - - - :MASTER_PORT

-- sync table metadata, but skip CREATE TABLE
SET uxmpp.shard_replication_factor TO 1;
SET uxmpp.shard_count TO 4;
SELECT CREATE_DISTRIBUTED_TABLE('SEG_TEST', 'X');

-- table should not show up in uxmpp_tables or uxmpp_shards
SELECT count(*) FROM uxmpp_tables WHERE table_name = 'SEG_TEST'::regclass;
SELECT count(*) FROM uxmpp_shards WHERE table_name = 'SEG_TEST'::regclass;
\c - - - :WORKER_1_PORT

-- should be able to see contents from worker
SELECT * FROM seg_test;

-- table should not show up in uxmpp_tables or uxmpp_shards
SELECT count(*) FROM uxmpp_tables WHERE table_name = 'SEG_TEST'::regclass;
SELECT count(*) FROM uxmpp_shards WHERE table_name = 'SEG_TEST'::regclass;

\c - - - :MASTER_PORT

-- test metadata sync in the presence of an extension-owned table
SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);

\c - - - :WORKER_1_PORT

-- should be able to see contents from worker
SELECT * FROM seg_test;

\c - - - :MASTER_PORT

CREATE SCHEMA ext_owned_tables;

SET search_path TO ext_owned_tables;

CREATE sequence my_seq_ext_1;
SELECT RUN_COMMAND_ON_WORKERS($$CREATE sequence ext_owned_tables.my_seq_ext_1;$$);
CREATE sequence my_seq_ext_2;
SELECT RUN_COMMAND_ON_WORKERS($$CREATE sequence ext_owned_tables.my_seq_ext_2;$$);

-- test distributed tables owned by extension
CREATE TABLE seg_test (x int, y bigserial, z int default nextval('my_seq_ext_1'));
SELECT RUN_COMMAND_ON_WORKERS($$CREATE TABLE ext_owned_tables.seg_test (x int, y bigserial, z int default nextval('ext_owned_tables.my_seq_ext_1'))$$);

INSERT INTO seg_test VALUES (42);

CREATE TABLE tcn_test (x int, y bigserial, z int default nextval('my_seq_ext_2'));
SELECT RUN_COMMAND_ON_WORKERS($$CREATE TABLE ext_owned_tables.tcn_test (x int, y bigserial, z int default nextval('ext_owned_tables.my_seq_ext_2'));$$);

INSERT INTO tcn_test VALUES (42);

-- pretend this table belongs to an extension
ALTER EXTENSION seg ADD TABLE ext_owned_tables.seg_test;
ALTER EXTENSION seg ADD SEQUENCE ext_owned_tables.my_seq_ext_1;
SELECT RUN_COMMAND_ON_WORKERS($$ALTER EXTENSION seg ADD TABLE ext_owned_tables.seg_test;$$);
SELECT RUN_COMMAND_ON_WORKERS($$ALTER EXTENSION seg ADD SEQUENCE ext_owned_tables.my_seq_ext_1;$$);


CREATE EXTENSION tcn;
ALTER EXTENSION tcn ADD TABLE ext_owned_tables.tcn_test;
ALTER EXTENSION tcn ADD SEQUENCE ext_owned_tables.my_seq_ext_2;
SELECT RUN_COMMAND_ON_WORKERS($$ALTER EXTENSION tcn ADD TABLE ext_owned_tables.tcn_test;$$);
SELECT RUN_COMMAND_ON_WORKERS($$ALTER EXTENSION tcn ADD SEQUENCE ext_owned_tables.my_seq_ext_2;$$);

SELECT CREATE_REFERENCE_TABLE('SEG_TEST');
SELECT CREATE_DISTRIBUTED_TABLE('TCN_TEST', 'X');

-- test metadata re-sync in the presence of an extension-owned table
-- and serial/sequences
SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);

-- also drops table on both worker and master
SET client_min_messages TO ERROR;
DROP SCHEMA ext_owned_tables CASCADE;
