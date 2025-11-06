\set VERBOSITY terse

SET uxmpp.next_shard_id TO 1510000;
SET uxmpp.shard_replication_factor TO 1;
SET uxmpp.enable_local_execution TO ON;
SET uxmpp.log_local_commands TO ON;

CREATE SCHEMA uxmpp_local_table_queries_mx;
SET search_path TO uxmpp_local_table_queries_mx;

-- ensure that coordinator is added to ux_dist_node
SET client_min_messages to ERROR;
SELECT 1 FROM master_add_node('localhost', :MASTER_PORT, groupId => 0);
RESET client_min_messages;

-- start metadata sync to worker 1
SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
SET uxmpp.shard_replication_factor TO 1;

CREATE TABLE dummy_reference_table(a int unique, b int);
SELECT CREATE_REFERENCE_TABLE('DUMMY_REFERENCE_TABLE');

CREATE TABLE uxmpp_local_table(a int, b int);
ALTER TABLE uxmpp_local_table ADD CONSTRAINT fkey_to_dummy_1 FOREIGN KEY (a) REFERENCES dummy_reference_table(a);

CREATE TABLE uxmpp_local_table_2(a int, b int);
ALTER TABLE uxmpp_local_table_2 ADD CONSTRAINT fkey_to_dummy_2 FOREIGN KEY (a) REFERENCES dummy_reference_table(a);

CREATE TABLE reference_table(a int, b int);
SELECT CREATE_REFERENCE_TABLE('REFERENCE_TABLE');

CREATE TABLE distributed_table(a int, b int);
SELECT CREATE_DISTRIBUTED_TABLE('DISTRIBUTED_TABLE', 'A');

\c - - - :WORKER_1_PORT
SET search_path TO uxmpp_local_table_queries_mx;

CREATE TABLE uxdb_local_table(a int, b int);

-- Define a helper function to truncate & insert some data into our test tables
-- We should call this function at some places in this test file to prevent
-- test to take a long time.
-- We shouldn't use LIMIT in INSERT SELECT queries to make the test faster as
-- LIMIT would force planner to wrap SELECT query in an intermediate result and
-- this might reduce the coverage of the test cases.
SET uxmpp.enable_metadata_sync TO OFF;
CREATE FUNCTION CLEAR_AND_INIT_TEST_TABLES() RETURNS void AS $$
    BEGIN
		SET client_min_messages to ERROR;

		TRUNCATE uxdb_local_table, uxmpp_local_table, reference_table, distributed_table, dummy_reference_table, uxmpp_local_table_2;

		INSERT INTO dummy_reference_table SELECT i, i FROM generate_series(0, 5) i;
		INSERT INTO uxmpp_local_table SELECT i, i FROM generate_series(0, 5) i;
		INSERT INTO uxmpp_local_table_2 SELECT i, i FROM generate_series(0, 5) i;
		INSERT INTO uxdb_local_table SELECT i, i FROM generate_series(0, 5) i;
		INSERT INTO distributed_table SELECT i, i FROM generate_series(0, 5) i;
		INSERT INTO reference_table SELECT i, i FROM generate_series(0, 5) i;

		RESET client_min_messages;
    END;
$$ LANGUAGE pluxsql;
RESET uxmpp.enable_metadata_sync;

----------------
---- SELECT ----
----------------

SELECT CLEAR_AND_INIT_TEST_TABLES();

-- join between uxmpp local tables and reference tables would succeed
SELECT COUNT(*) FROM uxmpp_local_table, reference_table WHERE uxmpp_local_table.a = reference_table.a;
SELECT * FROM uxmpp_local_table, reference_table WHERE uxmpp_local_table.a = reference_table.a ORDER BY 1,2,3,4 FOR UPDATE;

-- should work
WITH cte_1 AS
	(SELECT * FROM uxmpp_local_table, reference_table WHERE uxmpp_local_table.a = reference_table.a ORDER BY 1,2,3,4 FOR UPDATE)
SELECT COUNT(*) FROM cte_1;

-- should work as joins are between ctes
WITH cte_uxmpp_local_table AS
	(SELECT * FROM uxmpp_local_table),
cte_uxdb_local_table AS
	(SELECT * FROM uxdb_local_table),
cte_distributed_table AS
	(SELECT * FROM distributed_table)
SELECT COUNT(*) FROM cte_distributed_table, cte_uxmpp_local_table, cte_uxdb_local_table
WHERE  cte_uxmpp_local_table.a = 1 AND cte_distributed_table.a = 1;

-- should fail as we don't support direct joins between distributed/local tables
SELECT COUNT(*) FROM distributed_table d1, distributed_table d2, uxmpp_local_table;

-- local table inside subquery should just work
SELECT COUNT(*) FROM
(
	SELECT * FROM (SELECT * FROM uxmpp_local_table) as subquery_inner
) as subquery_top;

SELECT CLEAR_AND_INIT_TEST_TABLES();

-- join between uxmpp/uxdb local tables wouldn't work as uxmpp local table is on the coordinator
SELECT COUNT(*) FROM
(
	SELECT * FROM (SELECT COUNT(*) FROM uxmpp_local_table, uxdb_local_table) as subquery_inner
) as subquery_top;

-- should fail as we don't support direct joins between distributed/local tables
SELECT COUNT(*) FROM
(
	SELECT *, random() FROM (SELECT *, random() FROM uxmpp_local_table, distributed_table) as subquery_inner
) as subquery_top;

-- should fail as we don't support direct joins between distributed/local tables
SELECT COUNT(*) FROM
(
	SELECT *, random()
		FROM (
				WITH cte_1 AS (SELECT *, random() FROM uxmpp_local_table, distributed_table) SELECT * FROM cte_1) as subquery_inner
) as subquery_top;

-- should be  fine
SELECT COUNT(*) FROM
(
	SELECT *, random()
		FROM (
				WITH cte_1 AS (SELECT *, random() FROM uxmpp_local_table), cte_2  AS (SELECT * FROM distributed_table) SELECT COUNT(*) FROM cte_1, cte_2
				) as subquery_inner
) as subquery_top;

SELECT CLEAR_AND_INIT_TEST_TABLES();

-- prepared statement
PREPARE uxmpp_local_only AS SELECT COUNT(*) FROM uxmpp_local_table;

-- execute 6 times, local tables without params
EXECUTE uxmpp_local_only;
EXECUTE uxmpp_local_only;
EXECUTE uxmpp_local_only;
EXECUTE uxmpp_local_only;
EXECUTE uxmpp_local_only;
EXECUTE uxmpp_local_only;

-- execute 6 times, with param
PREPARE uxmpp_local_only_p(int) AS SELECT COUNT(*) FROM uxmpp_local_table WHERE a = $1;
EXECUTE uxmpp_local_only_p(1);
EXECUTE uxmpp_local_only_p(1);
EXECUTE uxmpp_local_only_p(1);
EXECUTE uxmpp_local_only_p(1);
EXECUTE uxmpp_local_only_p(1);
EXECUTE uxmpp_local_only_p(1);

-- do not evalute the function
-- show the logs
EXECUTE uxmpp_local_only_p(random());
EXECUTE uxmpp_local_only_p(random());

PREPARE mixed_query(int,  int, int) AS
	WITH cte_uxmpp_local_table AS
		(SELECT * FROM uxmpp_local_table WHERE a = $1),
	cte_uxdb_local_table AS
		(SELECT * FROM uxdb_local_table WHERE a = $2),
	cte_distributed_table AS
		(SELECT * FROM distributed_table WHERE a = $3),
	cte_mixes AS (SELECT * FROM cte_distributed_table, cte_uxmpp_local_table, cte_uxdb_local_table)
	SELECT COUNT(*) FROM cte_mixes;

EXECUTE mixed_query(1,2,3);
EXECUTE mixed_query(1,2,3);
EXECUTE mixed_query(1,2,3);
EXECUTE mixed_query(1,2,3);
EXECUTE mixed_query(1,2,3);
EXECUTE mixed_query(1,2,3);
EXECUTE mixed_query(1,2,3);

SELECT CLEAR_AND_INIT_TEST_TABLES();

-- anonymous columns
WITH a AS (SELECT a, '' FROM uxmpp_local_table GROUP BY a) SELECT a.a FROM a ORDER BY 1 LIMIT 5;
WITH a AS (SELECT b, '' FROM uxmpp_local_table WHERE a = 1) SELECT * FROM a, a b ORDER BY 1 LIMIT 5;

-- set operations should just work
SELECT * FROM uxmpp_local_table UNION SELECT * FROM uxdb_local_table UNION SELECT * FROM distributed_table ORDER BY 1,2;
(SELECT * FROM uxmpp_local_table ORDER BY 1,2 LIMIT 5) INTERSECT (SELECT i, i FROM generate_series(0, 100) i) ORDER BY 1, 2;

-- should just work as recursive planner kicks in
SELECT COUNT(*) FROM distributed_table WHERE a IN (SELECT a FROM uxmpp_local_table);
SELECT COUNT(*) FROM uxmpp_local_table  WHERE a IN (SELECT a FROM distributed_table);

SELECT COUNT(*) FROM reference_table WHERE a IN (SELECT a FROM uxmpp_local_table);
SELECT COUNT(*) FROM uxmpp_local_table  WHERE a IN (SELECT a FROM reference_table);


--  nested recursive queries should just work
SELECT COUNT(*)  FROM uxmpp_local_table
	WHERE a IN
	(SELECT a FROM distributed_table WHERE a IN
	 (SELECT b FROM uxmpp_local_table WHERE b IN (SELECT b FROM uxdb_local_table)));

-- local outer joins
SELECT COUNT(*) FROM uxmpp_local_table LEFT JOIN reference_table ON (true);
SELECT COUNT(*) FROM reference_table
  LEFT JOIN uxmpp_local_table ON (true)
  LEFT JOIN uxdb_local_table ON (true)
  LEFT JOIN reference_table r2 ON (true);

-- supported outer join
SELECT COUNT(*) FROM uxmpp_local_table LEFT JOIN distributed_table ON (true);

-- distinct in subquery on CTE
WITH one_row AS (
	SELECT a from uxmpp_local_table WHERE b = 1
)
SELECT
  *
FROM
  distributed_table
WHERE
  b IN (SELECT DISTINCT a FROM one_row)
ORDER BY
  1, 2
LIMIT
  1;

WITH one_row_2 AS (
	SELECT a from distributed_table WHERE b = 1
)
SELECT
  *
FROM
  uxmpp_local_table
WHERE
  b IN (SELECT DISTINCT a FROM one_row_2)
ORDER BY
  1 ,2
LIMIT
  1;

-- join between uxmpp local tables and distributed tables would fail
SELECT COUNT(*) FROM uxmpp_local_table, distributed_table;
SELECT * FROM uxmpp_local_table, distributed_table ORDER BY 1,2,3,4 FOR UPDATE;

-- join between uxmpp local table and uxdb local table would fail
-- as uxmpp local table is on the coordinator
SELECT COUNT(uxmpp_local_table.b), COUNT(uxdb_local_table.a)
FROM uxmpp_local_table, uxdb_local_table
WHERE uxmpp_local_table.a = uxdb_local_table.b;

-- select for update is just OK
SELECT * FROM uxmpp_local_table ORDER BY 1,2 FOR UPDATE;

---------------------------
----- INSERT SELECT -----
---------------------------

-- simple INSERT SELECT is OK

SELECT CLEAR_AND_INIT_TEST_TABLES();

INSERT INTO uxmpp_local_table
SELECT * from reference_table;

INSERT INTO reference_table
SELECT * from uxmpp_local_table;

INSERT INTO uxmpp_local_table
SELECT * from distributed_table;

INSERT INTO distributed_table
SELECT * from uxmpp_local_table;

INSERT INTO uxmpp_local_table
SELECT * from uxmpp_local_table_2;

INSERT INTO uxmpp_local_table
SELECT * from uxmpp_local_table_2
ORDER BY 1,2
LIMIT 10;

INSERT INTO uxmpp_local_table
SELECT * from uxdb_local_table;

INSERT INTO uxdb_local_table
SELECT * from uxmpp_local_table;

-- INSERT SELECT with local joins are OK

SELECT CLEAR_AND_INIT_TEST_TABLES();

INSERT INTO uxmpp_local_table
SELECT reference_table.* FROM reference_table
JOIN uxmpp_local_table ON (true);

INSERT INTO reference_table
SELECT reference_table.* FROM reference_table
JOIN uxmpp_local_table ON (true);

INSERT INTO reference_table
SELECT reference_table.* FROM reference_table, uxdb_local_table
JOIN uxmpp_local_table ON (true);

SELECT CLEAR_AND_INIT_TEST_TABLES();

INSERT INTO distributed_table
SELECT reference_table.* FROM reference_table
JOIN uxmpp_local_table ON (true);

INSERT INTO distributed_table
SELECT reference_table.* FROM reference_table, uxdb_local_table
JOIN uxmpp_local_table ON (true);

INSERT INTO uxdb_local_table
SELECT reference_table.* FROM reference_table
JOIN uxmpp_local_table ON (true);

-- INSERT SELECT that joins reference and distributed tables is also OK

SELECT CLEAR_AND_INIT_TEST_TABLES();

INSERT INTO uxmpp_local_table
SELECT reference_table.* FROM reference_table
JOIN distributed_table ON (true);

INSERT INTO uxmpp_local_table
SELECT reference_table.*
FROM reference_table, distributed_table;

-- INSERT SELECT that joins uxmpp local and distributed table directly will fail ..
INSERT INTO uxmpp_local_table
SELECT distributed_table.* FROM distributed_table
JOIN uxmpp_local_table ON (true);

-- .. but when wrapped into a CTE, join works fine
INSERT INTO uxmpp_local_table
SELECT distributed_table.* FROM distributed_table
JOIN (WITH cte AS (SELECT * FROM uxmpp_local_table) SELECT * FROM cte) as foo ON (true);

-- multi row insert is OK
INSERT INTO uxmpp_local_table VALUES (1, 2), (3, 4);

---------------------------
----- DELETE / UPDATE -----
---------------------------

-- modifications using uxmpp local tables and uxdb local tables
-- are not supported, see below four tests

SELECT CLEAR_AND_INIT_TEST_TABLES();

DELETE FROM uxmpp_local_table
USING uxdb_local_table
WHERE uxmpp_local_table.b = uxdb_local_table.b;

UPDATE uxmpp_local_table
SET b = 5
FROM uxdb_local_table
WHERE uxmpp_local_table.a = 3 AND uxmpp_local_table.b = uxdb_local_table.b;

DELETE FROM uxdb_local_table
USING uxmpp_local_table
WHERE uxmpp_local_table.b = uxdb_local_table.b;

UPDATE uxdb_local_table
SET b = 5
FROM uxmpp_local_table
WHERE uxmpp_local_table.a = 3 AND uxmpp_local_table.b = uxdb_local_table.b;

-- no direct joins supported
UPDATE distributed_table
SET b = 6
FROM uxmpp_local_table
WHERE uxmpp_local_table.a = distributed_table.a;

UPDATE reference_table
SET b = 6
FROM uxmpp_local_table
WHERE uxmpp_local_table.a = reference_table.a;

-- should not work, add HINT use CTEs
UPDATE uxmpp_local_table
SET b = 6
FROM distributed_table
WHERE uxmpp_local_table.a = distributed_table.a;

-- should work, add HINT use CTEs
UPDATE uxmpp_local_table
SET b = 6
FROM reference_table
WHERE uxmpp_local_table.a = reference_table.a;

-- should not work, add HINT use CTEs
DELETE FROM distributed_table
USING uxmpp_local_table
WHERE uxmpp_local_table.a = distributed_table.a;

-- should not work, add HINT use CTEs
DELETE FROM uxmpp_local_table
USING distributed_table
WHERE uxmpp_local_table.a = distributed_table.a;

DELETE FROM reference_table
USING uxmpp_local_table
WHERE uxmpp_local_table.a = reference_table.a;

-- should work, add HINT use CTEs
DELETE FROM uxmpp_local_table
USING reference_table
WHERE uxmpp_local_table.a = reference_table.a;

-- just works
DELETE FROM uxmpp_local_table
WHERE uxmpp_local_table.a IN (SELECT a FROM distributed_table);

-- just works
DELETE FROM uxmpp_local_table
WHERE uxmpp_local_table.a IN (SELECT a FROM reference_table);

-- just works
WITH distributed_table_cte AS (SELECT * FROM distributed_table)
UPDATE uxmpp_local_table
SET b = 6
FROM distributed_table_cte
WHERE uxmpp_local_table.a = distributed_table_cte.a;

-- just works
WITH reference_table_cte AS (SELECT * FROM reference_table)
UPDATE uxmpp_local_table
SET b = 6
FROM reference_table_cte
WHERE uxmpp_local_table.a = reference_table_cte.a;

------------------------
----- VIEW QUERIES -----
------------------------

CREATE MATERIALIZED VIEW mat_view_4 AS
SELECT COUNT(*)
FROM uxmpp_local_table
JOIN reference_table
USING (a);

-- ok
SELECT COUNT(*) FROM mat_view_4;

-- should work
SELECT COUNT(*) FROM distributed_table WHERE b in
(SELECT COUNT FROM mat_view_4);

SET uxmpp.enable_ddl_propagation TO OFF;
CREATE VIEW view_2 AS
SELECT COUNT(*)
FROM uxmpp_local_table
JOIN uxmpp_local_table_2 USING (a)
JOIN distributed_table USING (a);
RESET uxmpp.enable_ddl_propagation;

-- should fail as view contains direct local dist join
SELECT COUNT(*) FROM view_2;

SET uxmpp.enable_ddl_propagation TO OFF;
CREATE VIEW view_3
AS SELECT COUNT(*)
FROM uxmpp_local_table_2
JOIN reference_table
USING (a);
RESET uxmpp.enable_ddl_propagation;

-- ok
SELECT COUNT(*) FROM view_3;

-- view treated as subquery, so should work
SELECT COUNT(*) FROM view_3, distributed_table;

----------------------------------------------
-- Some other tests with subqueries & CTE's --
----------------------------------------------

SELECT CLEAR_AND_INIT_TEST_TABLES();

SELECT COUNT(*) AS a, COUNT(*) AS b
FROM reference_table
JOIN (SELECT COUNT(*) as a, COUNT(*) as b
      FROM uxmpp_local_table_2
      JOIN (SELECT COUNT(*) as a, COUNT(*) as b
            FROM uxdb_local_table
            JOIN (SELECT COUNT(*) as a, COUNT(*) as b
                  FROM reference_table as table_4677) subquery5108
            USING (a)) subquery7132
      USING (b)) subquery7294
USING (a);

-- direct join inside CTE not supported
WITH cte AS (
UPDATE uxmpp_local_table lt SET a = mt.a
FROM distributed_table mt WHERE mt.b = lt.b
RETURNING lt.b, lt.a
) SELECT * FROM cte JOIN distributed_table mt ON mt.b = cte.b ORDER BY 1,2,3,4;

-- join with CTE just works
UPDATE uxmpp_local_table
SET a=5
FROM (SELECT avg(distributed_table.b) as avg_b
      FROM distributed_table) as foo
WHERE
foo.avg_b = uxmpp_local_table.b;

-- should work
UPDATE distributed_table
SET b = avg_a
FROM (SELECT avg(uxmpp_local_table.a) as avg_a FROM uxmpp_local_table) as foo
WHERE foo.avg_a = distributed_table.a
RETURNING distributed_table.*;

-- it is unfortunate that recursive planner cannot detect this
-- but expected to not work
UPDATE uxmpp_local_table
SET a=5
FROM (SELECT b FROM distributed_table) AS foo
WHERE foo.b = uxmpp_local_table.b;

------------------------------------
-- test different execution paths --
------------------------------------

-- a bit different explain output than for uxdb local tables
EXPLAIN (COSTS FALSE)
INSERT INTO uxmpp_local_table
SELECT * FROM distributed_table
ORDER BY distributed_table.*
LIMIT 10;

-- show that we do not pull to coordinator
EXPLAIN (COSTS FALSE)
INSERT INTO uxmpp_local_table
SELECT * FROM uxmpp_local_table;

EXPLAIN (COSTS FALSE)
INSERT INTO uxmpp_local_table
SELECT reference_table.* FROM reference_table;

EXPLAIN (COSTS FALSE)
INSERT INTO uxmpp_local_table
SELECT reference_table.* FROM reference_table, uxdb_local_table;

-- show that we pull to coordinator when a distributed table is involved
EXPLAIN (COSTS FALSE)
INSERT INTO uxmpp_local_table
SELECT reference_table.* FROM reference_table, distributed_table;

-- truncate tables & add unique constraints to be able to define foreign keys
TRUNCATE reference_table, uxmpp_local_table, distributed_table;

\c - - - :MASTER_PORT
SET search_path TO uxmpp_local_table_queries_mx;
SET uxmpp.shard_replication_factor TO 1;

ALTER TABLE reference_table ADD CONSTRAINT pkey_ref PRIMARY KEY (a);
ALTER TABLE uxmpp_local_table ADD CONSTRAINT pkey_c PRIMARY KEY (a);

-- define a foreign key chain distributed table -> reference table -> uxmpp local table
-- to test sequential execution
ALTER TABLE distributed_table ADD CONSTRAINT fkey_dist_to_ref FOREIGN KEY(a) REFERENCES reference_table(a) ON DELETE RESTRICT;
ALTER TABLE reference_table ADD CONSTRAINT fkey_ref_to_local FOREIGN KEY(a) REFERENCES uxmpp_local_table(a) ON DELETE RESTRICT;

\c - - - :WORKER_1_PORT
SET search_path TO uxmpp_local_table_queries_mx;

INSERT INTO uxmpp_local_table VALUES (1);
INSERT INTO reference_table VALUES (1);

BEGIN;
    INSERT INTO uxmpp_local_table VALUES (1) ON CONFLICT (a) DO NOTHING;
    INSERT INTO distributed_table VALUES (1);

    -- should show sequential as first inserting into uxmpp local table
	-- would force the xact block to use sequential execution
    show uxmpp.multi_shard_modify_mode;
ROLLBACK;

BEGIN;
	TRUNCATE distributed_table;

	-- should error out as we truncated distributed_table via parallel execution
	TRUNCATE uxmpp_local_table  CASCADE;
ROLLBACK;

BEGIN;
	SET LOCAL uxmpp.multi_shard_modify_mode TO 'sequential';
	TRUNCATE distributed_table;

	-- should work fine as we already switched to sequential execution
	-- before parallel truncate
	TRUNCATE uxmpp_local_table  CASCADE;
ROLLBACK;

\c - - - :MASTER_PORT
SET search_path TO uxmpp_local_table_queries_mx;
SET uxmpp.shard_replication_factor TO 1;

ALTER TABLE distributed_table DROP CONSTRAINT fkey_dist_to_ref;

\c - - - :WORKER_1_PORT
SET search_path TO uxmpp_local_table_queries_mx;

BEGIN;
    INSERT INTO uxmpp_local_table VALUES (1) ON CONFLICT (a) DO NOTHING;
    show uxmpp.multi_shard_modify_mode;
ROLLBACK;

\c - - - :MASTER_PORT
SET search_path TO uxmpp_local_table_queries_mx;
SET uxmpp.shard_replication_factor TO 1;

-- remove uniqueness constraint and dependent foreign key constraint for next tests
ALTER TABLE reference_table DROP CONSTRAINT fkey_ref_to_local;
ALTER TABLE uxmpp_local_table DROP CONSTRAINT pkey_c;

\c - - - :WORKER_1_PORT
SET search_path TO uxmpp_local_table_queries_mx;

COPY  uxmpp_local_table(a) FROM  PROGRAM 'seq 1';

BEGIN;
	COPY  uxmpp_local_table(a) FROM  PROGRAM 'seq 1';
	COPY  uxmpp_local_table(a) FROM  PROGRAM 'seq 1';
COMMIT;

COPY uxmpp_local_table TO STDOUT;
COPY (SELECT * FROM uxmpp_local_table) TO STDOUT;

BEGIN;
  COPY uxmpp_local_table TO STDOUT;
COMMIT;

BEGIN;
  COPY (SELECT * FROM uxmpp_local_table) TO STDOUT;
COMMIT;

-- truncate test tables for next test
TRUNCATE uxmpp_local_table, reference_table, distributed_table;

BEGIN;
	INSERT INTO uxmpp_local_table VALUES (1), (2);

	SAVEPOINT sp1;
	INSERT INTO uxmpp_local_table VALUES (3), (4);

	ROLLBACK TO SAVEPOINT sp1;
	SELECT * FROM uxmpp_local_table ORDER BY 1,2;

	SAVEPOINT sp2;
	INSERT INTO uxmpp_local_table VALUES (3), (4);
	INSERT INTO distributed_table VALUES (3), (4);

	ROLLBACK TO SAVEPOINT sp2;
	SELECT * FROM uxmpp_local_table ORDER BY 1,2;
	SELECT * FROM distributed_table ORDER BY 1,2;

	SAVEPOINT sp3;
	INSERT INTO uxmpp_local_table VALUES (3), (2);
	INSERT INTO reference_table VALUES (3), (2);

	ROLLBACK TO SAVEPOINT sp3;
	SELECT * FROM uxmpp_local_table ORDER BY 1,2;
	SELECT * FROM reference_table ORDER BY 1,2;
COMMIT;

\c - - - :MASTER_PORT
-- cleanup at exit
DROP SCHEMA uxmpp_local_table_queries_mx CASCADE;
