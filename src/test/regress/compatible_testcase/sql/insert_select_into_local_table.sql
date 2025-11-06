CREATE SCHEMA INSERT_SELECT_INTO_LOCAL_TABLE;
SET SEARCH_PATH TO INSERT_SELECT_INTO_LOCAL_TABLE;

SET UXMPP.SHARD_COUNT = 4;
SET UXMPP.NEXT_SHARD_ID TO 11235800;


CREATE TABLE DIST_TABLE (A INT, B INT, C TEXT);
SELECT CREATE_DISTRIBUTED_TABLE('DIST_TABLE', 'A');

INSERT INTO DIST_TABLE VALUES (1, 6, 'TXT1'), (2, 7, 'TXT2'), (3, 8, 'TXT3');

CREATE TABLE NON_DIST_1 (A INT, B INT, C TEXT);
CREATE TABLE NON_DIST_2 (A INT, C TEXT);
CREATE TABLE NON_DIST_3 (A INT);


-- TEST NON-ROUTER QUERIES
INSERT INTO NON_DIST_1 SELECT * FROM DIST_TABLE;
INSERT INTO NON_DIST_2 SELECT A, C FROM DIST_TABLE;
INSERT INTO NON_DIST_3 SELECT A FROM DIST_TABLE;

SELECT * FROM NON_DIST_1 ORDER BY 1, 2, 3;
SELECT * FROM NON_DIST_2 ORDER BY 1, 2;
SELECT * FROM NON_DIST_3 ORDER BY 1;

TRUNCATE NON_DIST_1, NON_DIST_2, NON_DIST_3;


-- TEST ROUTER QUERIES
INSERT INTO NON_DIST_1 SELECT * FROM DIST_TABLE WHERE A = 1;
INSERT INTO NON_DIST_2 SELECT A, C FROM DIST_TABLE WHERE A = 1;
INSERT INTO NON_DIST_3 SELECT A FROM DIST_TABLE WHERE A = 1;

SELECT * FROM NON_DIST_1 ORDER BY 1, 2, 3;
SELECT * FROM NON_DIST_2 ORDER BY 1, 2;
SELECT * FROM NON_DIST_3 ORDER BY 1;

TRUNCATE NON_DIST_1, NON_DIST_2, NON_DIST_3;


-- TEST COLUMNS IN DIFFERENT ORDER
INSERT INTO NON_DIST_1(B, A, C) SELECT A, B, C FROM DIST_TABLE;
SELECT * FROM NON_DIST_1 ORDER BY 1, 2, 3;

TRUNCATE NON_DIST_1;


-- TEST EXPLAIN
EXPLAIN (COSTS FALSE) INSERT INTO NON_DIST_1 SELECT * FROM DIST_TABLE;
EXPLAIN (COSTS FALSE) INSERT INTO NON_DIST_1 SELECT * FROM DIST_TABLE WHERE A = 1;


-- TEST RETURNING
INSERT INTO NON_DIST_1 SELECT * FROM DIST_TABLE ORDER BY 1, 2, 3 RETURNING *;
INSERT INTO NON_DIST_1 SELECT * FROM DIST_TABLE WHERE A = 1 ORDER BY 1, 2, 3 RETURNING *;


-- TEST INSERT INTO A TABLE WITH UNIQUE
CREATE TABLE NON_DIST_UNIQUE (A INT UNIQUE, B INT);
INSERT INTO NON_DIST_UNIQUE SELECT A, B FROM DIST_TABLE;
SELECT * FROM NON_DIST_UNIQUE ORDER BY 1;
INSERT INTO NON_DIST_UNIQUE SELECT A+1, B FROM DIST_TABLE ON CONFLICT (A) DO NOTHING;
SELECT * FROM NON_DIST_UNIQUE ORDER BY 1;
INSERT INTO NON_DIST_UNIQUE SELECT A+2, B FROM DIST_TABLE ON CONFLICT (A) DO UPDATE SET B = EXCLUDED.B + NON_DIST_UNIQUE.B;
SELECT * FROM NON_DIST_UNIQUE ORDER BY 1;

INSERT INTO NON_DIST_UNIQUE
SELECT A+1, B FROM DIST_TABLE
UNION ALL
SELECT A+100, B FROM DIST_TABLE
ON CONFLICT (A) DO NOTHING;
SELECT * FROM NON_DIST_UNIQUE ORDER BY 1;

INSERT INTO NON_DIST_UNIQUE
SELECT A+1, B FROM DIST_TABLE
UNION ALL
SELECT A+100, B FROM DIST_TABLE
ON CONFLICT (A) DO UPDATE SET B = EXCLUDED.B + 1;
SELECT * FROM NON_DIST_UNIQUE ORDER BY 1;

WITH CTE1 AS (SELECT S FROM GENERATE_SERIES(1,10) S)
INSERT INTO NON_DIST_UNIQUE
WITH CTE2 AS (SELECT S FROM GENERATE_SERIES(1,10) S)
SELECT A+1, B FROM DIST_TABLE WHERE B IN (SELECT S FROM CTE1)
UNION ALL
SELECT S, S FROM CTE1
ON CONFLICT (A) DO NOTHING;
SELECT * FROM NON_DIST_UNIQUE ORDER BY 1;

DROP TABLE NON_DIST_UNIQUE;


-- TEST INSERT INTO A TABLE WITH DEFAULT
CREATE TABLE NON_DIST_DEFAULT (A INT, C TEXT DEFAULT 'DEF');
INSERT INTO NON_DIST_DEFAULT SELECT A FROM DIST_TABLE WHERE A = 1;
SELECT * FROM NON_DIST_DEFAULT ORDER BY 1, 2;
INSERT INTO NON_DIST_DEFAULT SELECT A FROM DIST_TABLE WHERE A > 1;
SELECT * FROM NON_DIST_DEFAULT ORDER BY 1, 2;
SELECT alter_table_set_access_method('NON_DIST_DEFAULT', 'COLUMNAR');
INSERT INTO NON_DIST_DEFAULT SELECT A, C FROM DIST_TABLE WHERE A = 1;
SELECT * FROM NON_DIST_DEFAULT ORDER BY 1, 2;
INSERT INTO NON_DIST_DEFAULT SELECT A, C FROM DIST_TABLE WHERE A > 1;
SELECT * FROM NON_DIST_DEFAULT ORDER BY 1, 2;
DROP TABLE NON_DIST_DEFAULT;


-- TEST CTES
WITH WITH_TABLE AS (SELECT A, C FROM DIST_TABLE ORDER BY A LIMIT 2) INSERT INTO NON_DIST_2 SELECT * FROM WITH_TABLE;
SELECT * FROM NON_DIST_2 ORDER BY 1, 2;

INSERT INTO NON_DIST_2 WITH WITH_TABLE AS (SELECT A, C FROM DIST_TABLE ORDER BY A LIMIT 2) SELECT * FROM WITH_TABLE;
SELECT * FROM NON_DIST_2 ORDER BY 1, 2;

TRUNCATE NON_DIST_2;

WITH DELETED_ROWS AS (DELETE FROM DIST_TABLE WHERE A < 3 RETURNING A, C) INSERT INTO NON_DIST_2 SELECT * FROM DELETED_ROWS;
SELECT * FROM DIST_TABLE ORDER BY 1, 2, 3;
SELECT * FROM NON_DIST_2 ORDER BY 1, 2;

TRUNCATE NON_DIST_2;
INSERT INTO DIST_TABLE VALUES (1, 6, 'TXT1'), (2, 7, 'TXT2');

WITH INSERT_TABLE AS (INSERT INTO NON_DIST_2 SELECT A, C FROM DIST_TABLE RETURNING *) SELECT * FROM INSERT_TABLE ORDER BY 1, 2;
SELECT * FROM NON_DIST_2 ORDER BY 1, 2;

TRUNCATE NON_DIST_2;


-- TEST PREPARE
PREPARE INSERT_SELECT_INTO_LOCAL AS INSERT INTO NON_DIST_2 SELECT A, C FROM DIST_TABLE WHERE A = 1;
EXECUTE INSERT_SELECT_INTO_LOCAL;
EXECUTE INSERT_SELECT_INTO_LOCAL;
EXECUTE INSERT_SELECT_INTO_LOCAL;
EXECUTE INSERT_SELECT_INTO_LOCAL;
EXECUTE INSERT_SELECT_INTO_LOCAL;
SELECT * FROM NON_DIST_2 ORDER BY 1, 2;
EXECUTE INSERT_SELECT_INTO_LOCAL;
SELECT * FROM NON_DIST_2 ORDER BY 1, 2;
TRUNCATE NON_DIST_2;
DEALLOCATE INSERT_SELECT_INTO_LOCAL;

PREPARE INSERT_SELECT_INTO_LOCAL(INT) AS INSERT INTO NON_DIST_2 SELECT A, C FROM DIST_TABLE WHERE A = $1;
EXECUTE INSERT_SELECT_INTO_LOCAL(2);
EXECUTE INSERT_SELECT_INTO_LOCAL(2);
EXECUTE INSERT_SELECT_INTO_LOCAL(2);
EXECUTE INSERT_SELECT_INTO_LOCAL(2);
EXECUTE INSERT_SELECT_INTO_LOCAL(2);
SELECT * FROM NON_DIST_2 ORDER BY 1, 2;
EXECUTE INSERT_SELECT_INTO_LOCAL(2);
SELECT * FROM NON_DIST_2 ORDER BY 1, 2;
TRUNCATE NON_DIST_2;
DEALLOCATE INSERT_SELECT_INTO_LOCAL;


PREPARE INSERT_SELECT_INTO_LOCAL(INT) AS INSERT INTO NON_DIST_2 SELECT A, C FROM DIST_TABLE WHERE B = $1;
EXECUTE INSERT_SELECT_INTO_LOCAL(8);
EXECUTE INSERT_SELECT_INTO_LOCAL(8);
EXECUTE INSERT_SELECT_INTO_LOCAL(8);
EXECUTE INSERT_SELECT_INTO_LOCAL(8);
EXECUTE INSERT_SELECT_INTO_LOCAL(8);
SELECT * FROM NON_DIST_2 ORDER BY 1, 2;
EXECUTE INSERT_SELECT_INTO_LOCAL(8);
SELECT * FROM NON_DIST_2 ORDER BY 1, 2;
TRUNCATE NON_DIST_2;
DEALLOCATE INSERT_SELECT_INTO_LOCAL;


-- TEST REFERENCE TABLE
CREATE TABLE REF_TABLE (A INT, B INT, C TEXT);
SELECT CREATE_REFERENCE_TABLE('REF_TABLE');
INSERT INTO REF_TABLE VALUES (1, 6, 'TXT1'), (2, 7, 'TXT2'), (3, 8, 'TXT3');
INSERT INTO NON_DIST_2 SELECT A, C FROM REF_TABLE;
SELECT * FROM NON_DIST_2 ORDER BY 1, 2;
TRUNCATE NON_DIST_2;

-- check issue https://github.com/uxmppdata/uxmpp/issues/5858
CREATE TABLE local_dest_table(
  col_1 integer,
  col_2 integer,
  col_3 text,
  col_4 text,
  drop_col text,
  col_5 bigint,
  col_6 text,
  col_7 text default 'COL_7',
  col_8 varchar
);

ALTER TABLE local_dest_table DROP COLUMN drop_col;

CREATE TABLE dist_source_table_1(
  int_col integer,
  drop_col text,
  text_col_1 text,
  dist_col integer,
  text_col_2 text
);
SELECT create_distributed_table('DIST_SOURCE_TABLE_1', 'DIST_COL');

ALTER TABLE dist_source_table_1 DROP COLUMN drop_col;

INSERT INTO dist_source_table_1 VALUES (1, 'VALUE', 1, 'VALUE');
INSERT INTO dist_source_table_1 VALUES (2, 'VALUE2', 1, 'VALUE');
INSERT INTO dist_source_table_1 VALUES (3, 'VALUE', 3, 'VALUE3');

CREATE TABLE dist_source_table_2(
  dist_col integer,
  int_col integer
);
SELECT create_distributed_table('DIST_SOURCE_TABLE_2', 'DIST_COL');

INSERT INTO dist_source_table_2 VALUES (1, 1);
INSERT INTO dist_source_table_2 VALUES (2, 2);
INSERT INTO dist_source_table_2 VALUES (4, 4);

CREATE TABLE local_source_table_1 AS SELECT * FROM dist_source_table_1;
CREATE TABLE local_source_table_2 AS SELECT * FROM dist_source_table_2;

/*
 * query_results_equal compares the effect of two queries on local_dest_table.
 * We use this to ensure that INSERT INTO local_dest_table SELECT behaves
 * the same when selecting from a regular table (uxdb handles it) and
 * a distributed table (UXmpp handles it).
 *
 * The queries are generated by calling format() on query_table twice,
 * once for each source_table argument.
 */
CREATE OR REPLACE FUNCTION query_results_equal(query_template text, source_table_1 text, source_table_2 text)
RETURNS bool
AS $$
DECLARE
	l1 local_dest_table[];
	l2 local_dest_table[];
BEGIN
	/* get the results using source_table_1 as source */
    TRUNCATE local_dest_table;
	EXECUTE format(query_template, source_table_1);
	SELECT array_agg(l) INTO l1
	FROM (SELECT * FROM local_dest_table ORDER BY 1, 2, 3, 4, 5, 6, 7, 8) l;

	/* get the results using source_table_2 as source */
    TRUNCATE local_dest_table;
	EXECUTE format(query_template, source_table_2);
	SELECT array_agg(l) INTO l2
	FROM (SELECT * FROM local_dest_table ORDER BY 1, 2, 3, 4, 5, 6, 7, 8) l;

	RAISE NOTICE 'l2=%', l1;
	RAISE NOTICE 'l2=%', l2;
	RETURN l1 = l2;
END;
$$ LANGUAGE pluxsql;

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table
  SELECT
    t1.dist_col,
    1,
    'STRING1',
    'STRING2',
    2,
    'STRING3',
    t1.text_col_1,
    t1.text_col_2
  FROM %1$s_1 t1
  WHERE t1.int_col IN (SELECT int_col FROM %1$s_2)
$$, 'LOCAL_SOURCE_TABLE', 'DIST_SOURCE_TABLE');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table
  SELECT
    t1.dist_col,
    1,
    'STRING1',
    'STRING2',
    2,
    'STRING3',
    t1.text_col_1,
    t1.text_col_2
  FROM %1$s t1
  returning *
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table (col_3, col_4) SELECT
    'STRING1',
    'STRING2'::text
  FROM %1$s t1
  returning *;
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table (col_7, col_4) SELECT
    'STRING1',
    'STRING2'::text
  FROM %1$s t1
  returning *;
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table (col_4, col_3) SELECT
    'STRING1',
    'STRING2'::text
  FROM %1$s t1
  WHERE dist_col = 1
  returning *;
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table (col_4, col_1)
  SELECT
    'STRING1',
     dist_col
  FROM %1$s
  UNION ALL
  SELECT
    'STRING',
     int_col
  FROM %1$s;
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  WITH cte1 AS (SELECT s FROM generate_series(1,10) s)
  INSERT INTO local_dest_table (col_4, col_1)
  SELECT
    'STRING1',
     dist_col
  FROM %1$s WHERE int_col IN (SELECT s FROM cte1)
  UNION ALL
  SELECT
    'STRING',
     int_col
  FROM %1$s WHERE int_col IN (SELECT s + 1 FROM cte1)
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  WITH cte1 AS (SELECT 'STRINGCTE', s FROM generate_series(1,10) s)
  INSERT INTO local_dest_table (col_4, col_1)
  SELECT
    'STRING1',
     dist_col
  FROM %1$s WHERE int_col IN (SELECT s FROM cte1)
  UNION ALL
  SELECT
    *
  FROM cte1
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table (col_3)
  SELECT t1.text_col_1
  FROM %1$s t1
  GROUP BY t1.text_col_1;
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table (col_1, col_2, col_3, col_5, col_6, col_7, col_8)
  SELECT
    max(t1.dist_col),
    3,
    'STRING_3',
    4,
    44,
    t1.text_col_1,
    'STRING_1000'
  FROM %1$s t1
  GROUP BY t1.text_col_2, t1.text_col_1;
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table (col_7, col_8)
  SELECT
    t1.text_col_1,
    'STRING_1000'
  FROM dist_source_table_1 t1
  GROUP BY t1.text_col_1;
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table (col_6, col_7, col_8)
  SELECT
    'STRING_4',
    t1.text_col_1,
    'STRING_1000'
  FROM %1$s t1
  GROUP BY t1.text_col_1;
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table (col_5, col_3)
  SELECT 12, 'STRING_11' FROM %1$s t1
  UNION
  SELECT int_col, 'STRING' FROM %1$s;
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table(col_3, col_2)
  SELECT text_col_1, count(*) FROM %1$s GROUP BY 1
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table(col_3, col_5)
  SELECT text_col_1, count(*)::int FROM %1$s GROUP BY 1
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

-- repeat above tests with UXmpp local table
SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table
  SELECT
    t1.dist_col,
    1,
    'STRING1',
    'STRING2',
    2,
    'STRING3',
    t1.text_col_1,
    t1.text_col_2
  FROM %1$s_1 t1
  WHERE t1.int_col IN (SELECT int_col FROM %1$s_2)
$$, 'LOCAL_SOURCE_TABLE', 'DIST_SOURCE_TABLE');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table
  SELECT
    t1.dist_col,
    1,
    'STRING1',
    'STRING2',
    2,
    'STRING3',
    t1.text_col_1,
    t1.text_col_2
  FROM %1$s t1
  returning *
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table (col_3, col_4) SELECT
    'STRING1',
    'STRING2'::text
  FROM %1$s t1
  returning *;
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table (col_7, col_4) SELECT
    'STRING1',
    'STRING2'::text
  FROM %1$s t1
  returning *;
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table (col_4, col_3) SELECT
    'STRING1',
    'STRING2'::text
  FROM %1$s t1
  WHERE dist_col = 1
  returning *;
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table (col_4, col_1)
  SELECT
    'STRING1',
     dist_col
  FROM %1$s
  UNION ALL
  SELECT
    'STRING',
     int_col
  FROM %1$s;
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  WITH cte1 AS (SELECT s FROM generate_series(1,10) s)
  INSERT INTO local_dest_table (col_4, col_1)
  SELECT
    'STRING1',
     dist_col
  FROM %1$s WHERE int_col IN (SELECT s FROM cte1)
  UNION ALL
  SELECT
    'STRING',
     int_col
  FROM %1$s WHERE int_col IN (SELECT s + 1 FROM cte1)
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  WITH cte1 AS (SELECT 'STRINGCTE', s FROM generate_series(1,10) s)
  INSERT INTO local_dest_table (col_4, col_1)
  SELECT
    'STRING1',
     dist_col
  FROM %1$s WHERE int_col IN (SELECT s FROM cte1)
  UNION ALL
  SELECT
    *
  FROM cte1
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table (col_3)
  SELECT t1.text_col_1
  FROM %1$s t1
  GROUP BY t1.text_col_1;
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table (col_1, col_2, col_3, col_5, col_6, col_7, col_8)
  SELECT
    max(t1.dist_col),
    3,
    'STRING_3',
    4,
    44,
    t1.text_col_1,
    'STRING_1000'
  FROM %1$s t1
  GROUP BY t1.text_col_2, t1.text_col_1;
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table (col_7, col_8)
  SELECT
    t1.text_col_1,
    'STRING_1000'
  FROM dist_source_table_1 t1
  GROUP BY t1.text_col_1;
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table (col_6, col_7, col_8)
  SELECT
    'STRING_4',
    t1.text_col_1,
    'STRING_1000'
  FROM %1$s t1
  GROUP BY t1.text_col_1;
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table (col_5, col_3)
  SELECT 12, 'STRING_11' FROM %1$s t1
  UNION
  SELECT int_col, 'STRING' FROM %1$s;
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table(col_3, col_2)
  SELECT text_col_1, count(*) FROM %1$s GROUP BY 1
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

SELECT * FROM query_results_equal($$
  INSERT INTO local_dest_table(col_3, col_5)
  SELECT text_col_1, count(*)::int FROM %1$s GROUP BY 1
$$, 'LOCAL_SOURCE_TABLE_1', 'DIST_SOURCE_TABLE_1');

-- go back to proper local table for remaining tests
TRUNCATE local_dest_table;
SELECT undistribute_table('LOCAL_SOURCE_TABLE_1');

-- use a sequence (cannot use query_results_equal, since sequence values would not match)
CREATE SEQUENCE seq;

BEGIN;
INSERT INTO local_dest_table (col_5, col_3)
SELECT 12, 'STRING_11' FROM dist_source_table_1
UNION
SELECT nextval('SEQ'), 'STRING' FROM dist_source_table_1;
SELECT * FROM local_dest_table ORDER BY 1,2,3,4,5,6,7,8;
ROLLBACK;

-- add a bigserial column
ALTER TABLE local_dest_table ADD COLUMN col_9 bigserial;

-- not supported due to limitations in nextval handling
INSERT INTO local_dest_table (col_5, col_3)
SELECT 12, 'STRING_11' FROM dist_source_table_1
UNION
SELECT 11, 'STRING' FROM dist_source_table_1;
SELECT * FROM local_dest_table ORDER BY 1,2,3,4,5,6,7,8;

BEGIN;
INSERT INTO local_dest_table(col_3, col_2)
SELECT text_col_1, count(*) FROM dist_source_table_1 GROUP BY 1;
SELECT * FROM local_dest_table ORDER BY 1,2,3,4,5,6,7,8;
ROLLBACK;

BEGIN;
INSERT INTO local_dest_table (col_4, col_3) SELECT
  'STRING1',
  'STRING2'::text
FROM dist_source_table_1 t1
WHERE dist_col = 1
RETURNING *;
ROLLBACK;

\set VERBOSITY TERSE
DROP SCHEMA INSERT_SELECT_INTO_LOCAL_TABLE CASCADE;
