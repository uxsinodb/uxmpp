ALTER SEQUENCE ux_catalog.ux_dist_shardid_seq RESTART 360005;
ALTER SEQUENCE ux_catalog.ux_dist_colocationid_seq RESTART 100000;

SET uxmpp.shard_replication_factor TO 1;

-- test that range and append distributed tables have coordinator replication
CREATE TABLE repmodel_test (a int);
SELECT create_distributed_table('REPMODEL_TEST', 'A', 'APPEND');
SELECT repmodel FROM ux_dist_partition WHERE logicalrelid='REPMODEL_TEST'::regclass;
DROP TABLE repmodel_test;

CREATE TABLE repmodel_test (a int);
SELECT create_distributed_table('REPMODEL_TEST', 'A', 'RANGE');
SELECT repmodel FROM ux_dist_partition WHERE logicalrelid='REPMODEL_TEST'::regclass;
DROP TABLE repmodel_test;

RESET uxmpp.shard_replication_factor;

ALTER SEQUENCE ux_catalog.ux_dist_shardid_seq RESTART 360025;

-- There should be no table on the worker node
\c - - :PUBLIC_WORKER_1_HOST :WORKER_1_PORT
SELECT relname FROM ux_class WHERE relname LIKE 'DATA_LOAD_TEST%';
\c - - :MASTER_HOST :MASTER_PORT

-- creating an index after loading data works
BEGIN;
CREATE TABLE data_load_test (col1 int, col2 text, col3 serial);
INSERT INTO data_load_test VALUES (132, 'hello');
SELECT create_distributed_table('DATA_LOAD_TEST', 'COL1');
CREATE INDEX data_load_test_idx ON data_load_test (col2);
DROP TABLE data_load_test;
END;

-- popping in and out of existence in the same transaction works
BEGIN;
CREATE TABLE data_load_test (col1 int, col2 text, col3 serial);
INSERT INTO data_load_test VALUES (132, 'hello');
SELECT create_distributed_table('DATA_LOAD_TEST', 'COL1');
DROP TABLE data_load_test;
END;

-- but dropping after a write on the distributed table is currently disallowed
BEGIN;
CREATE TABLE data_load_test (col1 int, col2 text, col3 serial);
INSERT INTO data_load_test VALUES (132, 'hello');
SELECT create_distributed_table('DATA_LOAD_TEST', 'COL1');
INSERT INTO data_load_test VALUES (243, 'world');
DROP TABLE data_load_test;
END;

-- Test data loading after dropping a column
CREATE TABLE data_load_test (col1 int, col2 text, col3 text, "COL4"")" int);
INSERT INTO data_load_test VALUES (132, 'hello', 'world');
INSERT INTO data_load_test VALUES (243, 'world', 'hello');
ALTER TABLE data_load_test DROP COLUMN col1;
SELECT create_distributed_table('DATA_LOAD_TEST', 'COL3');
SELECT * FROM data_load_test ORDER BY col2;
-- make sure the tuple went to the right shard
SELECT * FROM data_load_test WHERE col3 = 'world';
DROP TABLE data_load_test;

SET uxmpp.shard_replication_factor TO default;
SET uxmpp.shard_count to 4;

CREATE TABLE lineitem_hash_part (like lineitem);
SELECT create_distributed_table('LINEITEM_HASH_PART', 'L_ORDERKEY');

CREATE TABLE orders_hash_part (like orders);
SELECT create_distributed_table('ORDERS_HASH_PART', 'O_ORDERKEY');

CREATE UNLOGGED TABLE unlogged_table
(
	key text,
	value text
);
SELECT create_distributed_table('UNLOGGED_TABLE', 'KEY');
SELECT * FROM master_get_table_ddl_events('UNLOGGED_TABLE');

\c - - :PUBLIC_WORKER_1_HOST :WORKER_1_PORT
SELECT relpersistence FROM ux_class WHERE relname LIKE 'UNLOGGED_TABLE_%';
\c - - :MASTER_HOST :MASTER_PORT

-- Test rollback of create table
BEGIN;
CREATE TABLE rollback_table(id int, name varchar(20));
SELECT create_distributed_table('ROLLBACK_TABLE','ID');
ROLLBACK;

-- Table should not exist on the worker node
\c - - :PUBLIC_WORKER_1_HOST :WORKER_1_PORT
SELECT "COLUMN", "TYPE", "MODIFIERS" FROM table_desc WHERE relid = (SELECT oid FROM ux_class WHERE relname LIKE 'ROLLBACK_TABLE%');
\c - - :MASTER_HOST :MASTER_PORT

-- Insert 3 rows to make sure that copy after shard creation touches the same
-- worker node twice.
BEGIN;
CREATE TABLE rollback_table(id int, name varchar(20));
INSERT INTO rollback_table VALUES(1, 'Name_1');
INSERT INTO rollback_table VALUES(2, 'Name_2');
INSERT INTO rollback_table VALUES(3, 'Name_3');
SELECT create_distributed_table('ROLLBACK_TABLE','ID');
ROLLBACK;

-- Table should not exist on the worker node
\c - - :PUBLIC_WORKER_1_HOST :WORKER_1_PORT
SELECT "COLUMN", "TYPE", "MODIFIERS" FROM table_desc WHERE relid = (SELECT oid FROM ux_class WHERE relname LIKE 'ROLLBACK_TABLE%');
\c - - :MASTER_HOST :MASTER_PORT

BEGIN;
CREATE TABLE rollback_table(id int, name varchar(20));
SELECT create_distributed_table('ROLLBACK_TABLE','ID');
\copy rollback_table from stdin delimiter ','
1, 'name_1'
2, 'name_2'
3, 'name_3'
\.
CREATE INDEX rollback_index ON rollback_table(id);
COMMIT;

-- Check the table is created
SELECT count(*) FROM rollback_table;
DROP TABLE rollback_table;

BEGIN;
CREATE TABLE rollback_table(id int, name varchar(20));
SELECT create_distributed_table('ROLLBACK_TABLE','ID');
\copy rollback_table from stdin delimiter ','
1, 'name_1'
2, 'name_2'
3, 'name_3'
\.
ROLLBACK;

-- Table should not exist on the worker node
\c - - :PUBLIC_WORKER_1_HOST :WORKER_1_PORT
SELECT "COLUMN", "TYPE", "MODIFIERS" FROM table_desc WHERE relid = (SELECT oid FROM ux_class WHERE relname LIKE 'ROLLBACK_TABLE%');
\c - - :MASTER_HOST :MASTER_PORT

BEGIN;
CREATE TABLE tt1(id int);
SELECT create_distributed_table('TT1','ID');
CREATE TABLE tt2(id int);
SELECT create_distributed_table('TT2','ID');
INSERT INTO tt1 VALUES(1);
INSERT INTO tt2 SELECT * FROM tt1 WHERE id = 1;
COMMIT;

-- Table should exist on the worker node
\c - - :PUBLIC_WORKER_1_HOST :WORKER_1_PORT
SELECT "COLUMN", "TYPE", "MODIFIERS" FROM table_desc WHERE relid = 'PUBLIC.TT1_360069'::regclass;
SELECT "COLUMN", "TYPE", "MODIFIERS" FROM table_desc WHERE relid = 'PUBLIC.TT2_360073'::regclass;
\c - - :MASTER_HOST :MASTER_PORT

DROP TABLE tt1;
DROP TABLE tt2;

-- It is known that creating a table with master_create_empty_shard is not
-- transactional, so table stay remaining on the worker node after the rollback
BEGIN;
CREATE TABLE append_tt1(id int);
SELECT create_distributed_table('APPEND_TT1','ID','APPEND');
SELECT master_create_empty_shard('APPEND_TT1');
ROLLBACK;

-- Table exists on the worker node.
\c - - :PUBLIC_WORKER_1_HOST :WORKER_1_PORT
SELECT "COLUMN", "TYPE", "MODIFIERS" FROM table_desc WHERE relid = 'PUBLIC.APPEND_TT1_360077'::regclass;
\c - - :MASTER_HOST :MASTER_PORT

-- There should be no table on the worker node
\c - - :PUBLIC_WORKER_1_HOST :WORKER_1_PORT
SELECT "COLUMN", "TYPE", "MODIFIERS" FROM table_desc WHERE relid = (SELECT oid from ux_class WHERE relname LIKE 'PUBLIC.TT1%');
\c - - :MASTER_HOST :MASTER_PORT

-- Queries executing with router executor is allowed in the same transaction
-- with create_distributed_table
BEGIN;
CREATE TABLE tt1(id int);
INSERT INTO tt1 VALUES(1);
SELECT create_distributed_table('TT1','ID');
INSERT INTO tt1 VALUES(2);
SELECT * FROM tt1 WHERE id = 1;
COMMIT;

-- Placements should be created on the worker
\c - - :PUBLIC_WORKER_1_HOST :WORKER_1_PORT
SELECT "COLUMN", "TYPE", "MODIFIERS" FROM table_desc WHERE relid = 'PUBLIC.TT1_360078'::regclass;
\c - - :MASTER_HOST :MASTER_PORT

DROP TABLE tt1;

BEGIN;
CREATE TABLE tt1(id int);
SELECT create_distributed_table('TT1','ID');
DROP TABLE tt1;
COMMIT;

-- There should be no table on the worker node
\c - - :PUBLIC_WORKER_1_HOST :WORKER_1_PORT
SELECT "COLUMN", "TYPE", "MODIFIERS" FROM table_desc WHERE relid = (SELECT oid from ux_class WHERE  relname LIKE 'TT1%');
\c - - :MASTER_HOST :MASTER_PORT

-- Tests with create_distributed_table & DDL & DML commands

-- Test should pass since GetPlacementListConnection can provide connections
-- in this order of execution
CREATE TABLE sample_table(id int);
SELECT create_distributed_table('SAMPLE_TABLE','ID');

BEGIN;
CREATE TABLE stage_table (LIKE sample_table);
\COPY stage_table FROM stdin; -- Note that this operation is a local copy
1
2
3
4
\.
SELECT create_distributed_table('STAGE_TABLE', 'ID');
INSERT INTO sample_table SELECT * FROM stage_table;
DROP TABLE stage_table;
SELECT * FROM sample_table WHERE id = 3;
COMMIT;

-- Show that rows of sample_table are updated
SELECT count(*) FROM sample_table;
DROP table sample_table;

-- Test as create_distributed_table - copy - create_distributed_table - copy
-- This combination is used by tests written by some ORMs.
BEGIN;
CREATE TABLE tt1(id int);
SELECT create_distributed_table('TT1','ID');
\COPY tt1 from stdin;
1
2
3
\.
CREATE TABLE tt2(like tt1);
SELECT create_distributed_table('TT2','ID');
\COPY tt2 from stdin;
4
5
6
\.
INSERT INTO tt1 SELECT * FROM tt2;
SELECT * FROM tt1 WHERE id = 3;
SELECT * FROM tt2 WHERE id = 6;
END;

SELECT count(*) FROM tt1;


-- the goal of the following test is to make sure that
-- both create_reference_table and create_distributed_table
-- calls creates the schemas without leading to any deadlocks

-- first create reference table, then hash distributed table
BEGIN;

CREATE SCHEMA sc;
CREATE TABLE sc.ref(a int);
insert into sc.ref SELECT s FROM generate_series(0, 100) s;
SELECT create_reference_table('SC.REF');

CREATE TABLE sc.hash(a int);
insert into sc.hash SELECT s FROM generate_series(0, 100) s;
SELECT create_distributed_table('SC.HASH', 'A');

COMMIT;


-- first create hash distributed table, then reference table
BEGIN;

CREATE SCHEMA sc2;
CREATE TABLE sc2.hash(a int);
insert into sc2.hash SELECT s FROM generate_series(0, 100) s;
SELECT create_distributed_table('SC2.HASH', 'A');

CREATE TABLE sc2.ref(a int);
insert into sc2.ref SELECT s FROM generate_series(0, 100) s;
SELECT create_reference_table('SC2.REF');

COMMIT;

SET uxmpp.shard_count TO 4;

BEGIN;
CREATE SCHEMA sc3;
CREATE TABLE sc3.alter_replica_table
(
	name text,
	id int PRIMARY KEY
);
ALTER TABLE sc3.alter_replica_table REPLICA IDENTITY USING INDEX alter_replica_table_pkey;
SELECT create_distributed_table('SC3.ALTER_REPLICA_TABLE', 'ID');
COMMIT;
SELECT run_command_on_workers($$SELECT relreplident FROM ux_class join information_schema.tables AS tables ON (ux_class.relname=tables.table_name) WHERE relname LIKE 'ALTER_REPLICA_TABLE_%' AND table_schema='SC3' LIMIT 1$$);

BEGIN;
CREATE SCHEMA sc4;
CREATE TABLE sc4.alter_replica_table
(
	name text,
	id int PRIMARY KEY
);
INSERT INTO sc4.alter_replica_table(id) SELECT generate_series(1,100);
SET search_path = 'SC4';
ALTER TABLE alter_replica_table REPLICA IDENTITY USING INDEX alter_replica_table_pkey;
SELECT create_distributed_table('ALTER_REPLICA_TABLE', 'ID');
COMMIT;
SELECT run_command_on_workers($$SELECT relreplident FROM ux_class join information_schema.tables AS tables ON (ux_class.relname=tables.table_name) WHERE relname LIKE 'ALTER_REPLICA_TABLE_%' AND table_schema='SC4' LIMIT 1$$);
SET search_path = 'PUBLIC';

BEGIN;
CREATE SCHEMA sc5;
CREATE TABLE sc5.alter_replica_table
(
	name text,
	id int NOT NULL
);
INSERT INTO sc5.alter_replica_table(id) SELECT generate_series(1,100);
ALTER TABLE sc5.alter_replica_table REPLICA IDENTITY FULL;
SELECT create_distributed_table('SC5.ALTER_REPLICA_TABLE', 'ID');
COMMIT;
SELECT run_command_on_workers($$SELECT relreplident FROM ux_class join information_schema.tables AS tables ON (ux_class.relname=tables.table_name) WHERE relname LIKE 'ALTER_REPLICA_TABLE_%' AND table_schema='SC5' LIMIT 1$$);

BEGIN;
CREATE SCHEMA sc6;
CREATE TABLE sc6.alter_replica_table
(
	name text,
	id int NOT NULL
);
INSERT INTO sc6.alter_replica_table(id) SELECT generate_series(1,100);
CREATE UNIQUE INDEX unique_idx ON sc6.alter_replica_table(id);
ALTER TABLE sc6.alter_replica_table REPLICA IDENTITY USING INDEX unique_idx;
SELECT create_distributed_table('SC6.ALTER_REPLICA_TABLE', 'ID');
COMMIT;
SELECT run_command_on_workers($$SELECT relreplident FROM ux_class join information_schema.tables AS tables ON (ux_class.relname=tables.table_name) WHERE relname LIKE 'ALTER_REPLICA_TABLE_%' AND table_schema='SC6' LIMIT 1$$);

BEGIN;
CREATE TABLE alter_replica_table
(
	name text,
	id int NOT NULL
);
INSERT INTO alter_replica_table(id) SELECT generate_series(1,100);
CREATE UNIQUE INDEX unique_idx ON alter_replica_table(id);
ALTER TABLE alter_replica_table REPLICA IDENTITY USING INDEX unique_idx;
SELECT create_distributed_table('ALTER_REPLICA_TABLE', 'ID');
COMMIT;
SELECT run_command_on_workers($$SELECT relreplident FROM ux_class join information_schema.tables AS tables ON (ux_class.relname=tables.table_name) WHERE relname LIKE 'ALTER_REPLICA_TABLE_%' AND table_schema='PUBLIC' LIMIT 1$$);

DROP TABLE tt1;
DROP TABLE tt2;
DROP TABLE alter_replica_table;
DROP SCHEMA sc CASCADE;
DROP SCHEMA sc2 CASCADE;
DROP SCHEMA sc3 CASCADE;
DROP SCHEMA sc4 CASCADE;
DROP SCHEMA sc5 CASCADE;
DROP SCHEMA sc6 CASCADE;

CREATE TABLE shard_col_table (a INT, b INT);
CREATE TABLE shard_col_table_2 (a INT, b INT);

SELECT create_distributed_table('SHARD_COL_TABLE', 'A');

-- ensure there are no colocation group with 11 shards
SELECT count(*) FROM ux_dist_colocation WHERE shardcount = 11;
UPDATE ux_dist_colocation SET shardcount = 11 WHERE colocationid IN
(
	SELECT colocation_id FROM uxmpp_tables WHERE table_name = 'SHARD_COL_TABLE'::regclass
);

SELECT create_distributed_table('SHARD_COL_TABLE_2', 'A', shard_count:=11);

-- ensure shard_col_table and shard_col_table_2 are not colocated
SELECT a.colocation_id = b.colocation_id FROM uxmpp_tables a, uxmpp_tables b
	WHERE a.table_name = 'SHARD_COL_TABLE'::regclass AND b.table_name = 'SHARD_COL_TABLE_2'::regclass;

UPDATE ux_dist_colocation SET shardcount = 12 WHERE colocationid IN
(
	SELECT colocation_id FROM uxmpp_tables WHERE table_name = 'SHARD_COL_TABLE'::regclass
);

DROP TABLE shard_col_table, shard_col_table_2;
