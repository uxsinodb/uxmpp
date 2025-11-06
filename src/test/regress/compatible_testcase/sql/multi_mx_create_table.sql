--
-- MULTI_MX_CREATE_TABLE
--

ALTER SEQUENCE ux_catalog.ux_dist_shardid_seq RESTART 1220000;
ALTER SEQUENCE ux_catalog.ux_dist_colocationid_seq RESTART 1220000;

SELECT start_metadata_sync_to_node('localhost', :WORKER_1_PORT);
SELECT start_metadata_sync_to_node('localhost', :WORKER_2_PORT);

-- create schema to test schema support
CREATE SCHEMA uxmpp_mx_test_schema;
CREATE SCHEMA uxmpp_mx_test_schema_join_1;
CREATE SCHEMA uxmpp_mx_test_schema_join_2;

-- create UDFs that we're going to use in our tests
SET search_path TO public;
CREATE OR REPLACE FUNCTION simpleTestFunction(theValue integer)
    RETURNS text AS
$$
DECLARE
    strresult text;
BEGIN
    RETURN theValue * 3 / 2 + 1;
END;
$$
LANGUAGE 'pluxsql' IMMUTABLE;

SET search_path TO uxmpp_mx_test_schema;
CREATE OR REPLACE FUNCTION simpleTestFunction2(theValue integer)
    RETURNS text AS
$$
DECLARE
    strresult text;
BEGIN
    RETURN theValue * 3 / 2 + 1;
END;
$$
LANGUAGE 'pluxsql' IMMUTABLE;

CREATE FUNCTION public.immutable_append_mx(old_values int[], new_value int)
RETURNS int[] AS $$ SELECT old_values || new_value $$ LANGUAGE SQL IMMUTABLE;

CREATE OPERATOR uxmpp_mx_test_schema.=== (
    LEFTARG = int,
    RIGHTARG = int,
    PROCEDURE = int4eq,
    COMMUTATOR = ===,
    NEGATOR = !==,
    HASHES, MERGES
);

SET search_path TO public;
SELECT quote_ident(current_setting('lc_collate')) as current_locale \gset
CREATE COLLATION uxmpp_mx_test_schema.english (LOCALE=:CURRENT_LOCALE);

CREATE TYPE uxmpp_mx_test_schema.new_composite_type as (key1 text, key2 text);
CREATE TYPE order_side_mx AS ENUM ('buy', 'sell');

-- now create required stuff in the worker 1
\c - - - :WORKER_1_PORT

-- show that we do not support creating uxmpp local tables from mx workers for now
CREATE TABLE uxmpp_local_table(a int);
SELECT uxmpp_add_local_table_to_metadata('uxmpp_local_table');

SET search_path TO uxmpp_mx_test_schema;
-- create operator
CREATE OPERATOR uxmpp_mx_test_schema.=== (
    LEFTARG = int,
    RIGHTARG = int,
    PROCEDURE = int4eq,
    COMMUTATOR = ===,
    NEGATOR = !==,
    HASHES, MERGES
);

-- now create required stuff in the worker 2
\c - - - :WORKER_2_PORT

SET search_path TO uxmpp_mx_test_schema;

-- create operator
CREATE OPERATOR uxmpp_mx_test_schema.=== (
    LEFTARG = int,
    RIGHTARG = int,
    PROCEDURE = int4eq,
    COMMUTATOR = ===,
    NEGATOR = !==,
    HASHES, MERGES
);

-- connect back to the master, and do some more tests
\c - - - :MASTER_PORT

SET uxmpp.shard_replication_factor TO 1;
SET search_path TO public;

CREATE TABLE nation_hash(
    n_nationkey integer not null,
    n_name char(25) not null,
    n_regionkey integer not null,
    n_comment varchar(152)
);

SET uxmpp.shard_count TO 16;
SELECT CREATE_DISTRIBUTED_TABLE('NATION_HASH', 'N_NATIONKEY');

SET search_path TO uxmpp_mx_test_schema;

-- create mx tables that we're going to use for our tests
CREATE TABLE uxmpp_mx_test_schema.nation_hash(
    n_nationkey integer not null,
    n_name char(25) not null,
    n_regionkey integer not null,
    n_comment varchar(152)
);

SELECT CREATE_DISTRIBUTED_TABLE('NATION_HASH', 'N_NATIONKEY');

CREATE TABLE uxmpp_mx_test_schema_join_1.nation_hash (
    n_nationkey integer not null,
    n_name char(25) not null,
    n_regionkey integer not null,
    n_comment varchar(152));

SET uxmpp.shard_count TO 4;
SELECT CREATE_DISTRIBUTED_TABLE('UXMPP_MX_TEST_SCHEMA_JOIN_1.NATION_HASH', 'N_NATIONKEY');

CREATE TABLE uxmpp_mx_test_schema_join_1.nation_hash_2 (
    n_nationkey integer not null,
    n_name char(25) not null,
    n_regionkey integer not null,
    n_comment varchar(152));

SELECT CREATE_DISTRIBUTED_TABLE('UXMPP_MX_TEST_SCHEMA_JOIN_1.NATION_HASH_2', 'N_NATIONKEY');

SET search_path TO uxmpp_mx_test_schema_join_2;
CREATE TABLE nation_hash (
    n_nationkey integer not null,
    n_name char(25) not null,
    n_regionkey integer not null,
    n_comment varchar(152));

SELECT CREATE_DISTRIBUTED_TABLE('NATION_HASH', 'N_NATIONKEY');

SET search_path TO uxmpp_mx_test_schema;
CREATE TABLE nation_hash_collation_search_path(
    n_nationkey integer not null,
    n_name char(25) not null COLLATE english,
    n_regionkey integer not null,
    n_comment varchar(152)
);
SELECT CREATE_DISTRIBUTED_TABLE('NATION_HASH_COLLATION_SEARCH_PATH', 'N_NATIONKEY');

\COPY nation_hash_collation_search_path FROM STDIN with delimiter '|';
0|ALGERIA|0|haggle. carefully final deposits detect slyly agai
1|ARGENTINA|1|al foxes promise slyly according to the regular accounts. bold requests alon
2|BRAZIL|1|y alongside of the pending deposits. carefully special packages are about the ironic forges. slyly special
3|CANADA|1|eas hang ironic, silent packages. slyly regular packages are furiously over the tithes. fluffily bold
4|EGYPT|4|y above the carefully unusual theodolites. final dugouts are quickly across the furiously regular d
5|ETHIOPIA|0|ven packages wake quickly. regu
\.

CREATE TABLE uxmpp_mx_test_schema.nation_hash_composite_types(
    n_nationkey integer not null,
    n_name char(25) not null,
    n_regionkey integer not null,
    n_comment varchar(152),
    test_col uxmpp_mx_test_schema.new_composite_type
);

SELECT CREATE_DISTRIBUTED_TABLE('UXMPP_MX_TEST_SCHEMA.NATION_HASH_COMPOSITE_TYPES', 'N_NATIONKEY');

-- insert some data to verify composite type queries
\COPY uxmpp_mx_test_schema.nation_hash_composite_types FROM STDIN with delimiter '|';
0|ALGERIA|0|haggle. carefully final deposits detect slyly agai|(a,a)
1|ARGENTINA|1|al foxes promise slyly according to the regular accounts. bold requests alon|(a,b)
2|BRAZIL|1|y alongside of the pending deposits. carefully special packages are about the ironic forges. slyly special |(a,c)
3|CANADA|1|eas hang ironic, silent packages. slyly regular packages are furiously over the tithes. fluffily bold|(a,d)
4|EGYPT|4|y above the carefully unusual theodolites. final dugouts are quickly across the furiously regular d|(a,e)
5|ETHIOPIA|0|ven packages wake quickly. regu|(a,f)
\.

-- now create tpch tables
-- Create new table definitions for use in testing in distributed planning and
-- execution functionality. Also create indexes to boost performance.
SET search_path TO public;

CREATE TABLE lineitem_mx (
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
SET uxmpp.shard_count TO 16;
SELECT CREATE_DISTRIBUTED_TABLE('LINEITEM_MX', 'L_ORDERKEY');

CREATE INDEX lineitem_mx_time_index ON lineitem_mx (l_shipdate);

CREATE TABLE orders_mx (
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
SELECT CREATE_DISTRIBUTED_TABLE('ORDERS_MX', 'O_ORDERKEY');

CREATE TABLE customer_mx (
    c_custkey integer not null,
    c_name varchar(25) not null,
    c_address varchar(40) not null,
    c_nationkey integer not null,
    c_phone char(15) not null,
    c_acctbal decimal(15,2) not null,
    c_mktsegment char(10) not null,
    c_comment varchar(117) not null);

SELECT CREATE_REFERENCE_TABLE('CUSTOMER_MX');

CREATE TABLE nation_mx (
    n_nationkey integer not null,
    n_name char(25) not null,
    n_regionkey integer not null,
    n_comment varchar(152));

SELECT CREATE_REFERENCE_TABLE('NATION_MX');

CREATE TABLE part_mx (
    p_partkey integer not null,
    p_name varchar(55) not null,
    p_mfgr char(25) not null,
    p_brand char(10) not null,
    p_type varchar(25) not null,
    p_size integer not null,
    p_container char(10) not null,
    p_retailprice decimal(15,2) not null,
    p_comment varchar(23) not null);

SELECT CREATE_REFERENCE_TABLE('PART_MX');

CREATE TABLE supplier_mx
(
    s_suppkey integer not null,
    s_name char(25) not null,
    s_address varchar(40) not null,
    s_nationkey integer,
    s_phone char(15) not null,
    s_acctbal decimal(15,2) not null,
    s_comment varchar(101) not null
);

SELECT CREATE_REFERENCE_TABLE('SUPPLIER_MX');

-- Create test table for ddl
CREATE TABLE mx_ddl_table (
    key int primary key,
    value int
);

SET uxmpp.shard_count TO 4;
SELECT CREATE_DISTRIBUTED_TABLE('MX_DDL_TABLE', 'KEY', 'HASH');

-- Load some test data
COPY mx_ddl_table (key, value) FROM STDIN WITH (FORMAT 'CSV');
1,10
2,11
3,21
4,37
5,60
6,100
10,200
11,230
\.

-- test table for modifications
CREATE TABLE limit_orders_mx (
    id bigint PRIMARY KEY,
    symbol text NOT NULL,
    bidder_id bigint NOT NULL,
    placed_at timestamp NOT NULL,
    kind order_side_mx NOT NULL,
    limit_price decimal NOT NULL DEFAULT 0.00 CHECK (limit_price >= 0.00)
);

SET uxmpp.shard_count TO 2;
SELECT CREATE_DISTRIBUTED_TABLE('LIMIT_ORDERS_MX', 'ID');

-- test table for modifications
CREATE TABLE multiple_hash_mx (
    category text NOT NULL,
    data text NOT NULL
);

SELECT CREATE_DISTRIBUTED_TABLE('MULTIPLE_HASH_MX', 'CATEGORY');

SET uxmpp.shard_count TO 4;
CREATE TABLE app_analytics_events_mx (id bigserial, app_id integer, name text);
SELECT CREATE_DISTRIBUTED_TABLE('APP_ANALYTICS_EVENTS_MX', 'APP_ID');


CREATE TABLE researchers_mx (
    id bigint NOT NULL,
    lab_id int NOT NULL,
    name text NOT NULL
);

SET uxmpp.shard_count TO 2;
SELECT CREATE_DISTRIBUTED_TABLE('RESEARCHERS_MX', 'LAB_ID');

CREATE TABLE labs_mx (
    id bigint NOT NULL,
    name text NOT NULL
);

SET uxmpp.shard_count TO 1;
SELECT CREATE_DISTRIBUTED_TABLE('LABS_MX', 'ID');

-- now, for some special failures...
CREATE TABLE objects_mx (
    id bigint PRIMARY KEY,
    name text NOT NULL
);

SELECT CREATE_DISTRIBUTED_TABLE('OBJECTS_MX', 'ID', 'HASH');

CREATE TABLE articles_hash_mx (
    id bigint NOT NULL,
    author_id bigint NOT NULL,
    title varchar(20) NOT NULL,
    word_count integer
);

-- this table is used in router executor tests
CREATE TABLE articles_single_shard_hash_mx (LIKE articles_hash_mx);

SET uxmpp.shard_count TO 2;
SELECT CREATE_DISTRIBUTED_TABLE('ARTICLES_HASH_MX', 'AUTHOR_ID');

SET uxmpp.shard_count TO 1;
SELECT CREATE_DISTRIBUTED_TABLE('ARTICLES_SINGLE_SHARD_HASH_MX', 'AUTHOR_ID');

SET uxmpp.shard_count TO 4;
CREATE TABLE company_employees_mx (company_id int, employee_id int, manager_id int);
SELECT CREATE_DISTRIBUTED_TABLE('COMPANY_EMPLOYEES_MX', 'COMPANY_ID');

WITH shard_counts AS (
	SELECT logicalrelid, count(*) AS shard_count FROM ux_dist_shard GROUP BY logicalrelid
	)
SELECT logicalrelid, colocationid, shard_count, partmethod, repmodel
FROM ux_dist_partition NATURAL JOIN shard_counts
ORDER BY colocationid, logicalrelid;

-- check the uxmpp_tables view
SELECT table_name, uxmpp_table_type, distribution_column, shard_count, table_owner
FROM uxmpp_tables
ORDER BY table_name::text;

\c - - - :WORKER_1_PORT

SELECT table_name, uxmpp_table_type, distribution_column, shard_count, table_owner
FROM uxmpp_tables
ORDER BY table_name::text;

SELECT shard_name, table_name, uxmpp_table_type, shard_size FROM uxmpp_shards ORDER BY shard_name::text;

-- Show that altering type name is not supported from worker node
ALTER TYPE order_side_mx RENAME TO temp_order_side_mx;
