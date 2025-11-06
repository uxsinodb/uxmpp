--
-- MULTI_PREPARE_PLSQL
--

-- Many of the queries are taken from other regression test files
-- and converted into both plain SQL and PL/uxsql functions, which
-- use prepared statements internally.

-- many of the tests in this file is intended for testing non-fast-path
-- router planner, so we're explicitly disabling it in this file.
-- We've bunch of other tests that triggers fast-path-router
SET uxmpp.enable_fast_path_router_planner TO false;

CREATE FUNCTION pluxsql_test_1() RETURNS TABLE(count bigint) AS $$
DECLARE
BEGIN
     RETURN QUERY
         SELECT
			count(*)
		FROM
			orders;

END;
$$ LANGUAGE pluxsql;

CREATE FUNCTION pluxsql_test_2() RETURNS TABLE(count bigint) AS $$
DECLARE
BEGIN
     RETURN QUERY
		SELECT
			count(*)
		FROM
			orders, lineitem
		WHERE
			o_orderkey = l_orderkey;

END;
$$ LANGUAGE pluxsql;

CREATE FUNCTION pluxsql_test_3() RETURNS TABLE(count bigint) AS $$
DECLARE
BEGIN
     RETURN QUERY
		SELECT
			count(*)
		FROM
			orders, customer
		WHERE
			o_custkey = c_custkey;

END;
$$ LANGUAGE pluxsql;

CREATE FUNCTION pluxsql_test_4() RETURNS TABLE(count bigint) AS $$
DECLARE
BEGIN
     RETURN QUERY
		SELECT
			count(*)
		FROM
			orders, customer, lineitem
		WHERE
			o_custkey = c_custkey AND
			o_orderkey = l_orderkey;
END;
$$ LANGUAGE pluxsql;

CREATE FUNCTION pluxsql_test_5() RETURNS TABLE(count bigint) AS $$
DECLARE
BEGIN
     RETURN QUERY
		SELECT
			count(*)
		FROM
			lineitem, customer
		WHERE
			l_partkey = c_nationkey;
END;
$$ LANGUAGE pluxsql;

CREATE FUNCTION pluxsql_test_6(int) RETURNS TABLE(count bigint) AS $$
DECLARE
BEGIN
     RETURN QUERY
		SELECT
			count(*)
		FROM
			orders, lineitem
		WHERE
			o_orderkey = l_orderkey AND
			l_suppkey > $1;
END;
$$ LANGUAGE pluxsql;

CREATE FUNCTION pluxsql_test_7(text, text) RETURNS TABLE(supp_natadsion text, cusasdt_nation text, l_yeasdar int, sasdaum double precision) AS $$
DECLARE
BEGIN
	RETURN  QUERY
		SELECT
			supp_nation::text,
			cust_nation::text,
			l_year::int,
			sum(volume)::double precision AS revenue
		FROM
			(
			SELECT
				supp_nation,
				cust_nation,
				extract(year FROM l_shipdate) AS l_year,
				l_extendedprice * (1 - l_discount) AS volume
			FROM
				supplier,
				lineitem,
				orders,
				customer,
				(
				SELECT
					n1.n_nationkey AS supp_nation_key,
					n2.n_nationkey AS cust_nation_key,
					n1.n_name AS supp_nation,
					n2.n_name AS cust_nation
				FROM
					nation n1,
					nation n2
				WHERE
					(
					(n1.n_name = $1 AND n2.n_name = $2)
					OR (n1.n_name = $2 AND n2.n_name = $1)
					)
				) AS temp
				WHERE
				s_suppkey = l_suppkey
				AND o_orderkey = l_orderkey
				AND c_custkey = o_custkey
				AND s_nationkey = supp_nation_key
				AND c_nationkey = cust_nation_key
				AND l_shipdate between date '1995-01-01' AND date '1996-12-31'
			) AS shipping
		GROUP BY
			supp_nation,
			cust_nation,
			l_year
		ORDER BY
			supp_nation,
			cust_nation,
			l_year;
END;
$$ LANGUAGE pluxsql;

SET client_min_messages TO INFO;

-- now, run PL/uxsql functions
SELECT pluxsql_test_1();
SELECT pluxsql_test_2();
SELECT pluxsql_test_3();
SELECT pluxsql_test_4();
SELECT pluxsql_test_5();

-- run PL/uxsql functions with different parameters
SELECT pluxsql_test_6(155);
SELECT pluxsql_test_6(1555);
SELECT pluxsql_test_7('UNITED KINGDOM', 'CHINA');
SELECT pluxsql_test_7('FRANCE', 'GERMANY');

-- now, PL/uxsql functions with random order
SELECT pluxsql_test_6(155);
SELECT pluxsql_test_3();
SELECT pluxsql_test_7('FRANCE', 'GERMANY');
SELECT pluxsql_test_5();
SELECT pluxsql_test_1();
SELECT pluxsql_test_6(1555);
SELECT pluxsql_test_4();
SELECT pluxsql_test_7('UNITED KINGDOM', 'CHINA');
SELECT pluxsql_test_2();

-- run the tests which do not require re-partition
-- with real-time executor

-- now, run PL/uxsql functions
SELECT pluxsql_test_1();
SELECT pluxsql_test_2();

-- run PL/uxsql functions with different parameters
SELECT pluxsql_test_6(155);
SELECT pluxsql_test_6(1555);

-- test router executor parameterized PL/uxsql functions
CREATE TABLE pluxsql_table (
	key int,
	value int
);
SET uxmpp.shard_replication_factor TO 1;
SELECT create_distributed_table('pluxsql_table','key','hash');

CREATE FUNCTION no_parameter_insert() RETURNS void as $$
BEGIN
	INSERT INTO pluxsql_table (key) VALUES (0);
END;
$$ LANGUAGE pluxsql;

-- execute 6 times to trigger prepared statement usage
SELECT no_parameter_insert();
SELECT no_parameter_insert();
SELECT no_parameter_insert();
SELECT no_parameter_insert();
SELECT no_parameter_insert();
SELECT no_parameter_insert();

CREATE FUNCTION single_parameter_insert(key_arg int)
	RETURNS void as $$
BEGIN
	INSERT INTO pluxsql_table (key) VALUES (key_arg);
END;
$$ LANGUAGE pluxsql;

-- execute 6 times to trigger prepared statement usage
SELECT single_parameter_insert(1);
SELECT single_parameter_insert(2);
SELECT single_parameter_insert(3);
SELECT single_parameter_insert(4);
SELECT single_parameter_insert(5);
SELECT single_parameter_insert(6);

CREATE FUNCTION double_parameter_insert(key_arg int, value_arg int)
	RETURNS void as $$
BEGIN
	INSERT INTO pluxsql_table (key, value) VALUES (key_arg, value_arg);
END;
$$ LANGUAGE pluxsql;

-- execute 6 times to trigger prepared statement usage
SELECT double_parameter_insert(1, 10);
SELECT double_parameter_insert(2, 20);
SELECT double_parameter_insert(3, 30);
SELECT double_parameter_insert(4, 40);
SELECT double_parameter_insert(5, 50);
SELECT double_parameter_insert(6, 60);

CREATE FUNCTION non_partition_parameter_insert(value_arg int)
	RETURNS void as $$
BEGIN
	INSERT INTO pluxsql_table (key, value) VALUES (0, value_arg);
END;
$$ LANGUAGE pluxsql;

-- execute 6 times to trigger prepared statement usage
SELECT non_partition_parameter_insert(10);
SELECT non_partition_parameter_insert(20);
SELECT non_partition_parameter_insert(30);
SELECT non_partition_parameter_insert(40);
SELECT non_partition_parameter_insert(50);
SELECT non_partition_parameter_insert(60);

-- check inserted values
SELECT * FROM pluxsql_table ORDER BY key, value;

-- check router executor select
CREATE FUNCTION router_partition_column_select(key_arg int)
	RETURNS TABLE(key int, value int) AS $$
DECLARE
BEGIN
    RETURN QUERY
	SELECT
		pluxsql_table.key,
		pluxsql_table.value
	FROM
		pluxsql_table
	WHERE
		pluxsql_table.key = key_arg
	ORDER BY
		key,
		value;
END;
$$ LANGUAGE pluxsql;

-- execute 6 times to trigger prepared statement usage
SELECT router_partition_column_select(1);
SELECT router_partition_column_select(2);
SELECT router_partition_column_select(3);
SELECT router_partition_column_select(4);
SELECT router_partition_column_select(5);
SELECT router_partition_column_select(6);

CREATE FUNCTION router_non_partition_column_select(value_arg int)
	RETURNS TABLE(key int, value int) AS $$
DECLARE
BEGIN
    RETURN QUERY
	SELECT
		pluxsql_table.key,
		pluxsql_table.value
	FROM
		pluxsql_table
	WHERE
		pluxsql_table.key = 0 AND
		pluxsql_table.value = value_arg
	ORDER BY
		key,
		value;
END;
$$ LANGUAGE pluxsql;

-- execute 6 times to trigger prepared statement usage
SELECT router_non_partition_column_select(10);
SELECT router_non_partition_column_select(20);
SELECT router_non_partition_column_select(30);
SELECT router_non_partition_column_select(40);
SELECT router_non_partition_column_select(50);
SELECT router_non_partition_column_select(60);

-- check real-time executor
CREATE FUNCTION real_time_non_partition_column_select(value_arg int)
	RETURNS TABLE(key int, value int) AS $$
DECLARE
BEGIN
    RETURN QUERY
	SELECT
		pluxsql_table.key,
		pluxsql_table.value
	FROM
		pluxsql_table
	WHERE
		pluxsql_table.value = value_arg
	ORDER BY
		key,
		value;
END;
$$ LANGUAGE pluxsql;

-- execute 6 times to trigger prepared statement usage
SELECT real_time_non_partition_column_select(10);
SELECT real_time_non_partition_column_select(20);
SELECT real_time_non_partition_column_select(30);
SELECT real_time_non_partition_column_select(40);
SELECT real_time_non_partition_column_select(50);
SELECT real_time_non_partition_column_select(60);

CREATE FUNCTION real_time_partition_column_select(key_arg int)
	RETURNS TABLE(key int, value int) AS $$
DECLARE
BEGIN
    RETURN QUERY
	SELECT
		pluxsql_table.key,
		pluxsql_table.value
	FROM
		pluxsql_table
	WHERE
		pluxsql_table.key = key_arg OR
		pluxsql_table.value = 10
	ORDER BY
		key,
		value;
END;
$$ LANGUAGE pluxsql;

-- execute 6 times to trigger prepared statement usage
SELECT real_time_partition_column_select(1);
SELECT real_time_partition_column_select(2);
SELECT real_time_partition_column_select(3);
SELECT real_time_partition_column_select(4);
SELECT real_time_partition_column_select(5);
SELECT real_time_partition_column_select(6);

CREATE FUNCTION task_tracker_non_partition_column_select(value_arg int)
	RETURNS TABLE(key int, value int) AS $$
DECLARE
BEGIN
    RETURN QUERY
	SELECT
		pluxsql_table.key,
		pluxsql_table.value
	FROM
		pluxsql_table
	WHERE
		pluxsql_table.value = value_arg
	ORDER BY
		key,
		value;
END;
$$ LANGUAGE pluxsql;

-- execute 6 times to trigger prepared statement usage
SELECT task_tracker_non_partition_column_select(10);
SELECT task_tracker_non_partition_column_select(20);
SELECT task_tracker_non_partition_column_select(30);
SELECT task_tracker_non_partition_column_select(40);
SELECT task_tracker_non_partition_column_select(50);
SELECT real_time_non_partition_column_select(60);

CREATE FUNCTION task_tracker_partition_column_select(key_arg int)
	RETURNS TABLE(key int, value int) AS $$
DECLARE
BEGIN
    RETURN QUERY
	SELECT
		pluxsql_table.key,
		pluxsql_table.value
	FROM
		pluxsql_table
	WHERE
		pluxsql_table.key = key_arg OR
		pluxsql_table.value = 10
	ORDER BY
		key,
		value;
END;
$$ LANGUAGE pluxsql;

-- execute 6 times to trigger prepared statement usage
SELECT task_tracker_partition_column_select(1);
SELECT task_tracker_partition_column_select(2);
SELECT task_tracker_partition_column_select(3);
SELECT task_tracker_partition_column_select(4);
SELECT task_tracker_partition_column_select(5);
SELECT task_tracker_partition_column_select(6);


-- check updates
CREATE FUNCTION partition_parameter_update(int, int) RETURNS void as $$
BEGIN
	UPDATE pluxsql_table SET value = $2 WHERE key = $1;
END;
$$ LANGUAGE pluxsql;

-- execute 6 times to trigger prepared statement usage
SELECT partition_parameter_update(1, 11);
SELECT partition_parameter_update(2, 21);
SELECT partition_parameter_update(3, 31);
SELECT partition_parameter_update(4, 41);
SELECT partition_parameter_update(5, 51);
SELECT partition_parameter_update(6, 61);

CREATE FUNCTION non_partition_parameter_update(int, int) RETURNS void as $$
BEGIN
	UPDATE pluxsql_table SET value = $2 WHERE key = 0 AND value = $1;
END;
$$ LANGUAGE pluxsql;

-- execute 6 times to trigger prepared statement usage
SELECT non_partition_parameter_update(10, 12);
SELECT non_partition_parameter_update(20, 22);
SELECT non_partition_parameter_update(30, 32);
SELECT non_partition_parameter_update(40, 42);
SELECT non_partition_parameter_update(50, 52);
SELECT non_partition_parameter_update(60, 62);

-- check table after updates
SELECT * FROM pluxsql_table ORDER BY key, value;

-- check deletes
CREATE FUNCTION partition_parameter_delete(int, int) RETURNS void as $$
BEGIN
	DELETE FROM pluxsql_table WHERE key = $1 AND value = $2;
END;
$$ LANGUAGE pluxsql;

-- execute 6 times to trigger prepared statement usage
SELECT partition_parameter_delete(1, 11);
SELECT partition_parameter_delete(2, 21);
SELECT partition_parameter_delete(3, 31);
SELECT partition_parameter_delete(4, 41);
SELECT partition_parameter_delete(5, 51);
SELECT partition_parameter_delete(6, 61);

CREATE FUNCTION  non_partition_parameter_delete(int) RETURNS void as $$
BEGIN
	DELETE FROM pluxsql_table WHERE key = 0 AND value = $1;
END;
$$ LANGUAGE pluxsql;

-- execute 6 times to trigger prepared statement usage
SELECT non_partition_parameter_delete(12);
SELECT non_partition_parameter_delete(22);
SELECT non_partition_parameter_delete(32);
SELECT non_partition_parameter_delete(42);
SELECT non_partition_parameter_delete(52);
SELECT non_partition_parameter_delete(62);

-- check table after deletes
SELECT * FROM pluxsql_table ORDER BY key, value;

-- check whether we can handle execute parameters
CREATE TABLE execute_parameter_test (key int, val date);
SELECT create_distributed_table('execute_parameter_test', 'key');
DO LANGUAGE PLUXSQL $$
BEGIN
 EXECUTE 'INSERT INTO execute_parameter_test VALUES (3, $1)' USING date '2000-01-01';
 EXECUTE 'INSERT INTO execute_parameter_test VALUES (3, $1)' USING NULL::date;
END;
$$;
DROP TABLE execute_parameter_test;

-- check whether we can handle parameters + default
CREATE TABLE func_parameter_test (
    key text NOT NULL,
    seq int4 NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (key, seq)

);
SELECT create_distributed_table('func_parameter_test', 'key');

CREATE OR REPLACE FUNCTION insert_with_max(pkey text) RETURNS VOID AS
$BODY$
    DECLARE
        max_seq int4;
    BEGIN
        SELECT MAX(seq) INTO max_seq
        FROM func_parameter_test
        WHERE func_parameter_test.key = pkey;

        IF max_seq IS NULL THEN
            max_seq := 0;
        END IF;

        INSERT INTO func_parameter_test(key, seq) VALUES (pkey, max_seq + 1);
    END;
$BODY$
LANGUAGE pluxsql;

SELECT insert_with_max('key');
SELECT insert_with_max('key');
SELECT insert_with_max('key');
SELECT insert_with_max('key');
SELECT insert_with_max('key');
SELECT insert_with_max('key');

SELECT key, seq FROM func_parameter_test ORDER BY seq;

DROP FUNCTION insert_with_max(text);
DROP TABLE func_parameter_test;

-- test prepared DDL, mainly to verify we don't mess up the query tree
CREATE TABLE prepare_ddl (x int, y int);
SELECT create_distributed_table('prepare_ddl', 'x');

CREATE OR REPLACE FUNCTION ddl_in_pluxsql()
RETURNS VOID  AS
$BODY$
BEGIN
    CREATE INDEX prepared_index ON public.prepare_ddl(x);
    DROP INDEX prepared_index;
END;
$BODY$ LANGUAGE pluxsql;

SELECT ddl_in_pluxsql();
SELECT ddl_in_pluxsql();

-- test prepared ddl with multi search path to make sure the schema name doesn't leak on
-- to the cached statement
CREATE OR REPLACE FUNCTION ddl_in_pluxsql()
RETURNS VOID  AS
$BODY$
BEGIN
    CREATE INDEX prepared_index ON prepare_ddl(x);
END;
$BODY$ LANGUAGE pluxsql;

CREATE SCHEMA otherschema;
SET search_path TO otherschema, public;

SELECT ddl_in_pluxsql();
DROP INDEX prepared_index;

-- this creates the same table it 'otherschema'. If there is a leak the index will not be
-- created on this table, but instead on the table in the public schema
CREATE TABLE prepare_ddl (x int, y int);
SELECT create_distributed_table('prepare_ddl', 'x');

SELECT ddl_in_pluxsql();
-- verify the index is created in the correct schema
SELECT schemaname, indexrelname FROM ux_stat_all_indexes WHERE indexrelname = 'prepared_index';

-- cleanup
DROP TABLE prepare_ddl;
RESET search_path;

-- test prepared COPY
CREATE OR REPLACE FUNCTION copy_in_pluxsql()
RETURNS VOID  AS
$BODY$
BEGIN
    COPY prepare_ddl (x) FROM PROGRAM 'echo 1' WITH CSV;
END;
$BODY$ LANGUAGE pluxsql;

SELECT copy_in_pluxsql();
SELECT copy_in_pluxsql();

-- test prepared COPY on a non-distributed table
CREATE TABLE local_ddl (x int);

CREATE OR REPLACE FUNCTION local_copy_in_pluxsql()
RETURNS VOID  AS
$BODY$
BEGIN
    COPY local_ddl (x) FROM PROGRAM 'echo 1' WITH CSV;
END;
$BODY$ LANGUAGE pluxsql;

SELECT local_copy_in_pluxsql();
SELECT local_copy_in_pluxsql();

-- types statements should not crash nor leak schema specifications on to cached statements

CREATE TYPE prepare_ddl_type AS (x int, y int);
SET search_path TO 'otherschema', public;

CREATE OR REPLACE FUNCTION public.type_ddl_pluxsql()
RETURNS void
LANGUAGE pluxsql
AS $function$
DECLARE
BEGIN
        ALTER TYPE prepare_ddl_type RENAME TO prepare_ddl_type_backup;
END;
$function$;

SELECT type_ddl_pluxsql();
-- create same type in new schema, owner of this new type should change
CREATE TYPE prepare_ddl_type AS (x int, y int);
SELECT type_ddl_pluxsql();

-- find all renamed types to verify the schema name didn't leak, nor a crash happened
SELECT nspname, typname FROM ux_type JOIN ux_namespace ON ux_namespace.oid = ux_type.typnamespace WHERE typname = 'prepare_ddl_type_backup';

DROP TYPE prepare_ddl_type_backup;
RESET search_path;

DROP TYPE prepare_ddl_type_backup;
DROP FUNCTION type_ddl_pluxsql();
DROP FUNCTION ddl_in_pluxsql();
DROP FUNCTION copy_in_pluxsql();
DROP TABLE prepare_ddl;
DROP TABLE local_ddl;
DROP SCHEMA otherschema;

-- clean-up functions
DROP FUNCTION pluxsql_test_1();
DROP FUNCTION pluxsql_test_2();
DROP FUNCTION pluxsql_test_3();
DROP FUNCTION pluxsql_test_4();
DROP FUNCTION pluxsql_test_5();
DROP FUNCTION pluxsql_test_6(int);
DROP FUNCTION pluxsql_test_7(text, text);
DROP FUNCTION no_parameter_insert();
DROP FUNCTION single_parameter_insert(int);
DROP FUNCTION double_parameter_insert(int, int);
DROP FUNCTION non_partition_parameter_insert(int);
DROP FUNCTION router_partition_column_select(int);
DROP FUNCTION router_non_partition_column_select(int);
DROP FUNCTION real_time_non_partition_column_select(int);
DROP FUNCTION real_time_partition_column_select(int);
DROP FUNCTION task_tracker_non_partition_column_select(int);
DROP FUNCTION task_tracker_partition_column_select(int);
DROP FUNCTION partition_parameter_update(int, int);
DROP FUNCTION non_partition_parameter_update(int, int);
DROP FUNCTION partition_parameter_delete(int, int);
DROP FUNCTION non_partition_parameter_delete(int);
