--
-- MULTI_CREATE_TABLE
--

-- Create new table definitions for use in testing in distributed planning and
-- execution functionality. Also create indexes to boost performance. Since we
-- need to cover both reference join and partitioned join, we have created
-- reference and hash-distributed version of orders, customer and part tables.

SET uxmpp.next_shard_id TO 360000;

CREATE TABLE lineitem (
	l_orderkey bigint not null,
	l_partkey integer not null,
	l_suppkey integer not null,
	l_linenumber integer not null,
	l_quantity decimal(15, 2) not null,
	l_extendedprice decimal(15, 2) not null,
	l_discount decimal(15, 2) not null,
	l_tax decimal(15, 2) not null,
	l_returnflag char(1) not null,
	l_linestatus char(1) not null,
	l_shipdate date not null,
	l_commitdate date not null,
	l_receiptdate date not null,
	l_shipinstruct char(25) not null,
	l_shipmode char(10) not null,
	l_comment varchar(44) not null,
	PRIMARY KEY(l_orderkey, l_linenumber) );
SELECT create_distributed_table('LINEITEM', 'L_ORDERKEY', 'HASH', SHARD_COUNT := 2);

CREATE INDEX lineitem_time_index ON lineitem (l_shipdate);

CREATE TABLE orders (
	o_orderkey bigint not null,
	o_custkey integer not null,
	o_orderstatus char(1) not null,
	o_totalprice decimal(15,2) not null,
	o_orderdate date not null,
	o_orderpriority char(15) not null,
	o_clerk char(15) not null,
	o_shippriority integer not null,
	o_comment varchar(79) not null,
	PRIMARY KEY(o_orderkey) );
SELECT create_distributed_table('ORDERS', 'O_ORDERKEY', 'HASH', COLOCATE_WITH := 'LINEITEM');

CREATE TABLE orders_reference (
	o_orderkey bigint not null,
	o_custkey integer not null,
	o_orderstatus char(1) not null,
	o_totalprice decimal(15,2) not null,
	o_orderdate date not null,
	o_orderpriority char(15) not null,
	o_clerk char(15) not null,
	o_shippriority integer not null,
	o_comment varchar(79) not null,
	PRIMARY KEY(o_orderkey) );
SELECT create_reference_table('ORDERS_REFERENCE');


CREATE TABLE customer (
	c_custkey integer not null,
	c_name varchar(25) not null,
	c_address varchar(40) not null,
	c_nationkey integer not null,
	c_phone char(15) not null,
	c_acctbal decimal(15,2) not null,
	c_mktsegment char(10) not null,
	c_comment varchar(117) not null);
SELECT create_reference_table('CUSTOMER');

CREATE TABLE customer_append (
	c_custkey integer not null,
	c_name varchar(25) not null,
	c_address varchar(40) not null,
	c_nationkey integer not null,
	c_phone char(15) not null,
	c_acctbal decimal(15,2) not null,
	c_mktsegment char(10) not null,
	c_comment varchar(117) not null);
SELECT create_distributed_table('CUSTOMER_APPEND', 'C_CUSTKEY', 'APPEND');
SELECT master_create_empty_shard('CUSTOMER_APPEND');

CREATE TABLE nation (
	n_nationkey integer not null,
	n_name char(25) not null,
	n_regionkey integer not null,
	n_comment varchar(152));

SELECT create_reference_table('NATION');

CREATE TABLE part (
	p_partkey integer not null,
	p_name varchar(55) not null,
	p_mfgr char(25) not null,
	p_brand char(10) not null,
	p_type varchar(25) not null,
	p_size integer not null,
	p_container char(10) not null,
	p_retailprice decimal(15,2) not null,
	p_comment varchar(23) not null);
SELECT create_reference_table('PART');

CREATE TABLE part_append (
	p_partkey integer not null,
	p_name varchar(55) not null,
	p_mfgr char(25) not null,
	p_brand char(10) not null,
	p_type varchar(25) not null,
	p_size integer not null,
	p_container char(10) not null,
	p_retailprice decimal(15,2) not null,
	p_comment varchar(23) not null);
SELECT create_distributed_table('PART_APPEND', 'P_PARTKEY', 'APPEND');
SELECT master_create_empty_shard('PART_APPEND');

CREATE TABLE supplier
(
	s_suppkey integer not null,
	s_name char(25) not null,
	s_address varchar(40) not null,
	s_nationkey integer,
	s_phone char(15) not null,
	s_acctbal decimal(15,2) not null,
	s_comment varchar(101) not null
);
SELECT create_reference_table('SUPPLIER');

-- create a single shard supplier table which is not
-- a reference table
CREATE TABLE supplier_single_shard
(
	s_suppkey integer not null,
 	s_name char(25) not null,
 	s_address varchar(40) not null,
 	s_nationkey integer,
 	s_phone char(15) not null,
  	s_acctbal decimal(15,2) not null,
  	s_comment varchar(101) not null
);
SELECT create_distributed_table('SUPPLIER_SINGLE_SHARD', 'S_SUPPKEY', 'HASH', SHARD_COUNT := 1 );

CREATE TABLE mx_table_test (col1 int, col2 text);

SET uxmpp.next_shard_id TO 360013;

-- Test initial data loading
CREATE TABLE data_load_test (col1 int, col2 text, col3 serial);
INSERT INTO data_load_test VALUES (132, 'hello');
INSERT INTO data_load_test VALUES (243, 'world');

-- table must be empty when using append- or range-partitioning
SELECT create_distributed_table('DATA_LOAD_TEST', 'COL1', 'APPEND');
SELECT create_distributed_table('DATA_LOAD_TEST', 'COL1', 'RANGE');

-- create_distributed_table creates shards and copies data into the distributed table
SELECT create_distributed_table('DATA_LOAD_TEST', 'COL1');
SELECT * FROM data_load_test ORDER BY col1;
DROP TABLE data_load_test;

-- test queries on distributed tables with no shards
CREATE TABLE no_shard_test (col1 int, col2 text);
SELECT create_distributed_table('NO_SHARD_TEST', 'COL1', 'APPEND');
SELECT * FROM no_shard_test WHERE col1 > 1;
DROP TABLE no_shard_test;

CREATE TABLE no_shard_test (col1 int, col2 text);
SELECT create_distributed_table('NO_SHARD_TEST', 'COL1', 'RANGE');
SELECT * FROM no_shard_test WHERE col1 > 1;
DROP TABLE no_shard_test;

-- ensure writes in the same transaction as create_distributed_table are visible
BEGIN;
CREATE TABLE data_load_test (col1 int, col2 text, col3 serial);
INSERT INTO data_load_test VALUES (132, 'hello');
SELECT create_distributed_table('DATA_LOAD_TEST', 'COL1');
INSERT INTO data_load_test VALUES (243, 'world');
END;
SELECT * FROM data_load_test ORDER BY col1;
DROP TABLE data_load_test;

-- creating co-located distributed tables in the same transaction works
BEGIN;
CREATE TABLE data_load_test1 (col1 int, col2 text, col3 serial);
INSERT INTO data_load_test1 VALUES (132, 'hello');
SELECT create_distributed_table('DATA_LOAD_TEST1', 'COL1');

CREATE TABLE data_load_test2 (col1 int, col2 text, col3 serial);
INSERT INTO data_load_test2 VALUES (132, 'world');
SELECT create_distributed_table('DATA_LOAD_TEST2', 'COL1');

SELECT a.col2 ||' '|| b.col2
FROM data_load_test1 a JOIN data_load_test2 b USING (col1)
WHERE col1 = 132;

DROP TABLE data_load_test1, data_load_test2;
END;

-- distributing catalog tables is not supported
SELECT create_distributed_table('UX_CLASS', 'RELNAME');
SELECT create_reference_table('UX_CLASS');


-- test shard_count parameter
-- first set uxmpp.shard_count so we know the parameter works
SET uxmpp.shard_count TO 10;

CREATE TABLE shard_count_table (a INT, b TEXT);
CREATE TABLE shard_count_table_2 (a INT, b TEXT);

SELECT create_distributed_table('SHARD_COUNT_TABLE', 'A', SHARD_COUNT:=5);
SELECT shard_count FROM uxmpp_tables WHERE table_name::text = 'SHARD_COUNT_TABLE';

SELECT create_distributed_table('SHARD_COUNT_TABLE_2', 'A', SHARD_COUNT:=0);
SELECT create_distributed_table('SHARD_COUNT_TABLE_2', 'A', SHARD_COUNT:=-100);
SELECT create_distributed_table('SHARD_COUNT_TABLE_2', 'A', SHARD_COUNT:=64001);

-- shard count with colocate with table should error
SELECT create_distributed_table('SHARD_COUNT_TABLE_2', 'A', SHARD_COUNT:=12, COLOCATE_WITH:='SHARD_COUNT');

-- none should not error
SELECT create_distributed_table('SHARD_COUNT_TABLE_2', 'A', SHARD_COUNT:=12, COLOCATE_WITH:='NONE');

DROP TABLE shard_count_table, shard_count_table_2;

-- test shard splitting doesn't break shard_count parameter
-- when shard count is given table needs to have exactly that
-- many shards, regardless of shard splitting on other tables

-- ensure there is no colocation group with 9 shards
SELECT count(*) FROM ux_dist_colocation WHERE shardcount = 9;
SET uxmpp.shard_count TO 9;
SET uxmpp.shard_replication_factor TO 1;

CREATE TABLE shard_split_table (a int, b int);
SELECT create_distributed_table ('SHARD_SPLIT_TABLE', 'A');
SELECT 1 FROM isolate_tenant_to_new_shard('SHARD_SPLIT_TABLE', 5, shard_transfer_mode => 'BLOCK_WRITES');

-- show the difference in ux_dist_colocation and uxmpp_tables shard counts
SELECT
	(
		SELECT shardcount FROM ux_dist_colocation WHERE colocationid IN
		(
			SELECT colocation_id FROM uxmpp_tables WHERE table_name = 'SHARD_SPLIT_TABLE'::regclass
		)
	) AS "UX_DIST_COLOCATION",
	(SELECT shard_count FROM uxmpp_tables WHERE table_name = 'SHARD_SPLIT_TABLE'::regclass) AS "UXMPP_TABLES";

CREATE TABLE shard_split_table_2 (a int, b int);
SELECT create_distributed_table ('SHARD_SPLIT_TABLE_2', 'A', SHARD_COUNT:=9);

SELECT a.colocation_id = b.colocation_id FROM uxmpp_tables a, uxmpp_tables b
	WHERE a.table_name = 'SHARD_SPLIT_TABLE'::regclass AND b.table_name = 'SHARD_SPLIT_TABLE_2'::regclass;

SELECT shard_count FROM uxmpp_tables WHERE table_name = 'SHARD_SPLIT_TABLE_2'::regclass;

-- also check we don't break regular behaviour
CREATE TABLE shard_split_table_3 (a int, b int);
SELECT create_distributed_table ('SHARD_SPLIT_TABLE_3', 'A');

SELECT a.colocation_id = b.colocation_id FROM uxmpp_tables a, uxmpp_tables b
	WHERE a.table_name = 'SHARD_SPLIT_TABLE'::regclass AND b.table_name = 'SHARD_SPLIT_TABLE_3'::regclass;

SELECT shard_count FROM uxmpp_tables WHERE table_name = 'SHARD_SPLIT_TABLE_3'::regclass;

DROP TABLE shard_split_table, shard_split_table_2, shard_split_table_3;

-- test a shard count with an empty default colocation group
-- ensure there is no colocation group with 13 shards
SELECT count(*) FROM ux_dist_colocation WHERE shardcount = 13;
SET uxmpp.shard_count TO 13;

CREATE TABLE shard_count_drop_table (a int);
SELECT create_distributed_table('SHARD_COUNT_DROP_TABLE', 'A');
DROP TABLE shard_count_drop_table;

CREATE TABLE shard_count_table_3 (a int);
SELECT create_distributed_table('SHARD_COUNT_TABLE_3', 'A', shard_count:=13);

SELECT shardcount FROM ux_dist_colocation WHERE colocationid IN
(
	SELECT colocation_id FROM uxmpp_tables WHERE table_name = 'SHARD_COUNT_TABLE_3'::regclass
);

CREATE TEMP TABLE temp_table(a int);
-- make sure temp table cannot be distributed and we give a good error
select create_distributed_table('TEMP_TABLE', 'A');
select create_reference_table('TEMP_TABLE');
DROP TABLE temp_table;

DROP TABLE shard_count_table_3;
