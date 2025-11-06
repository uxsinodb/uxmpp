SHOW server_version \gset
SELECT substring(:'server_version', '\d+')::int >= 14 AS SERVER_VERSION_GE_14
\gset
\if :SERVER_VERSION_GE_14
\else
\q
\endif

create schema ux14;
set search_path to ux14;
SET uxmpp.shard_replication_factor TO 1;
SET uxmpp.next_shard_id TO 980000;
SET uxmpp.shard_count TO 2;

-- test the new vacuum option, process_toast and also auto option for index_cleanup
CREATE TABLE t1 (a int);
SELECT create_distributed_table('T1','A');
SET uxmpp.log_remote_commands TO ON;
VACUUM (FULL) t1;
VACUUM (FULL, PROCESS_TOAST) t1;
VACUUM (FULL, PROCESS_TOAST true) t1;
VACUUM (FULL, PROCESS_TOAST false) t1;
VACUUM (PROCESS_TOAST false) t1;
VACUUM (INDEX_CLEANUP AUTO) t1;
VACUUM (INDEX_CLEANUP) t1;
VACUUM (INDEX_CLEANUP AuTo) t1;
VACUUM (INDEX_CLEANUP false) t1;
VACUUM (INDEX_CLEANUP true) t1;
VACUUM (INDEX_CLEANUP "autox") t1;
VACUUM (FULL, FREEZE, VERBOSE false, ANALYZE, SKIP_LOCKED, INDEX_CLEANUP, PROCESS_TOAST, TRUNCATE) t1;
VACUUM (FULL, FREEZE false, VERBOSE false, ANALYZE false, SKIP_LOCKED false, INDEX_CLEANUP "auto", PROCESS_TOAST true, TRUNCATE false) t1;

-- vacuum (process_toast true) should be vacuuming toast tables (default is true)
CREATE TABLE local_vacuum_table(name text);
select reltoastrelid from ux_class where relname='LOCAL_VACUUM_TABLE'
\gset

SELECT relfrozenxid AS frozenxid FROM ux_class WHERE oid=:RELTOASTRELID::regclass
\gset
VACUUM (FREEZE, PROCESS_TOAST true) local_vacuum_table;
SELECT relfrozenxid::text::integer > :FROZENXID AS frozen_performed FROM ux_class
WHERE oid=:RELTOASTRELID::regclass;

-- vacuum (process_toast false) should not be vacuuming toast tables (default is true)
SELECT relfrozenxid AS frozenxid FROM ux_class WHERE oid=:RELTOASTRELID::regclass
\gset
VACUUM (FREEZE, PROCESS_TOAST false) local_vacuum_table;
SELECT relfrozenxid::text::integer = :FROZENXID AS frozen_not_performed FROM ux_class
WHERE oid=:RELTOASTRELID::regclass;

DROP TABLE local_vacuum_table;
SET uxmpp.log_remote_commands TO OFF;

create table dist(a int, b int);
select create_distributed_table('DIST','A');
create index idx on dist(a);

set uxmpp.log_remote_commands to on;
-- make sure that we send the tablespace option
SET uxmpp.multi_shard_modify_mode TO 'sequential';
reindex(TABLESPACE test_tablespace) index idx;
reindex(TABLESPACE test_tablespace, verbose) index idx;
reindex(TABLESPACE test_tablespace, verbose false) index idx ;
reindex(verbose, TABLESPACE test_tablespace) index idx ;
-- should error saying table space doesn't exist
reindex(TABLESPACE test_tablespace1) index idx;
reset uxmpp.log_remote_commands;
-- CREATE STATISTICS only allow simple column references
CREATE TABLE tbl1(a timestamp, b int);
SELECT create_distributed_table('TBL1','A');
-- the last one should error out
CREATE STATISTICS s1 (dependencies) ON a, b FROM tbl1;
CREATE STATISTICS s2 (mcv) ON a, b FROM tbl1;
CREATE STATISTICS s3 (ndistinct) ON date_trunc('month', a), date_trunc('day', a) FROM tbl1;
set uxmpp.log_remote_commands to off;

-- error out in case of ALTER TABLE .. DETACH PARTITION .. CONCURRENTLY/FINALIZE
-- only if it's a distributed partitioned table
CREATE TABLE par (a INT UNIQUE) PARTITION BY RANGE(a);
CREATE TABLE par_1 PARTITION OF par FOR VALUES FROM (1) TO (4);
CREATE TABLE par_2 PARTITION OF par FOR VALUES FROM (5) TO (8);
-- works as it's not distributed
ALTER TABLE par DETACH PARTITION par_1 CONCURRENTLY;
-- errors out
SELECT create_distributed_table('PAR','A');
ALTER TABLE par DETACH PARTITION par_2 CONCURRENTLY;
ALTER TABLE par DETACH PARTITION par_2 FINALIZE;


-- test column compression propagation in distribution
SET uxmpp.shard_replication_factor TO 1;
CREATE TABLE col_compression (a TEXT COMPRESSION uxlz, b TEXT);
SELECT create_distributed_table('COL_COMPRESSION', 'A', shard_count:=4);

SELECT attname || ' ' || attcompression::text AS column_compression FROM ux_attribute WHERE attrelid::regclass::text LIKE 'COL\_COMPRESSION%' AND attnum > 0 ORDER BY 1;
SELECT result AS column_compression FROM run_command_on_workers($$SELECT ARRAY(
SELECT attname || ' ' || attcompression::text FROM ux_attribute WHERE attrelid::regclass::text LIKE 'UX14.COL\_COMPRESSION%' AND attnum > 0 ORDER BY 1
)$$);

-- test column compression propagation in rebalance
SELECT shardid INTO moving_shard FROM uxmpp_shards WHERE table_name='COL_COMPRESSION'::regclass AND nodeport=:WORKER_1_PORT LIMIT 1;
SELECT uxmpp_move_shard_placement((SELECT * FROM moving_shard), :'PUBLIC_WORKER_1_HOST', :WORKER_1_PORT, :'PUBLIC_WORKER_2_HOST', :WORKER_2_PORT, shard_transfer_mode := 'BLOCK_WRITES');
SELECT rebalance_table_shards('COL_COMPRESSION', rebalance_strategy := 'BY_SHARD_COUNT', shard_transfer_mode := 'BLOCK_WRITES');
SELECT public.wait_for_resource_cleanup();
SELECT result AS column_compression FROM run_command_on_workers($$SELECT ARRAY(
SELECT attname || ' ' || attcompression::text FROM ux_attribute WHERE attrelid::regclass::text LIKE 'UX14.COL\_COMPRESSION%' AND attnum > 0 ORDER BY 1
)$$);

-- test propagation of ALTER TABLE .. ALTER COLUMN .. SET COMPRESSION ..
ALTER TABLE col_compression ALTER COLUMN b SET COMPRESSION uxlz;
ALTER TABLE col_compression ALTER COLUMN a SET COMPRESSION default;
SELECT result AS column_compression FROM run_command_on_workers($$SELECT ARRAY(
SELECT attname || ' ' || attcompression::text FROM ux_attribute WHERE attrelid::regclass::text LIKE 'UX14.COL\_COMPRESSION%' AND attnum > 0 ORDER BY 1
)$$);

-- test propagation of ALTER TABLE .. ADD COLUMN .. COMPRESSION ..
ALTER TABLE col_compression ADD COLUMN c TEXT COMPRESSION uxlz;
SELECT result AS column_compression FROM run_command_on_workers($$SELECT ARRAY(
SELECT attname || ' ' || attcompression::text FROM ux_attribute WHERE attrelid::regclass::text LIKE 'UX14.COL\_COMPRESSION%' AND attnum > 0 ORDER BY 1
)$$);

-- test attaching to a partitioned table with column compression
CREATE TABLE col_comp_par (a TEXT COMPRESSION uxlz, b TEXT) PARTITION BY RANGE (a);
SELECT create_distributed_table('COL_COMP_PAR', 'A');

CREATE TABLE col_comp_par_1 PARTITION OF col_comp_par FOR VALUES FROM ('ABC') TO ('DEF');

SELECT result AS column_compression FROM run_command_on_workers($$SELECT ARRAY(
SELECT attname || ' ' || attcompression::text FROM ux_attribute WHERE attrelid::regclass::text LIKE 'UX14.COL\_COMP\_PAR\_1\_%' AND attnum > 0 ORDER BY 1
)$$);

RESET uxmpp.multi_shard_modify_mode;

-- test procedure OUT parameters with procedure pushdown
CREATE TABLE prctbl(val int primary key);

CREATE OR REPLACE PROCEDURE insert_data(arg1 integer)
LANGUAGE PLUXSQL
AS $$
BEGIN
RAISE NOTICE 'PROC WITH NO OUT ARGS';
INSERT INTO ux14.prctbl VALUES (arg1);
END;
$$;

CREATE PROCEDURE insert_data_out(val integer, INOUT res text)
LANGUAGE PLUXSQL
AS $$
BEGIN
RAISE NOTICE 'PROC WITH OUT ARGS';
INSERT INTO ux14.prctbl VALUES (val);
res := 'INSERT_DATA_OUT():PROC-RESULT'::text;
END
$$;

CREATE FUNCTION insert_data_out_fn(val integer, OUT res text)
RETURNS TEXT
LANGUAGE PLUXSQL
AS $$
BEGIN
RAISE NOTICE 'FUNC WITH OUT ARGS';
INSERT INTO ux14.prctbl VALUES (val);
res := 'INSERT_DATA_OUT_FN():FUNC-RESULT'::text;
END;
$$;

CREATE OR REPLACE PROCEDURE proc_varargs(
    IN inp INT,
    INOUT total NUMERIC,
    INOUT average NUMERIC,
    VARIADIC list NUMERIC[])
AS $$
BEGIN
   SELECT INTO total SUM(list[i])
   FROM generate_subscripts(list, 1) g(i);

   SELECT INTO average AVG(list[i])
   FROM generate_subscripts(list, 1) g(i);

END; $$
LANGUAGE pluxsql;

CREATE OR REPLACE PROCEDURE proc_varargs_inout(
    IN inp INT,
    INOUT total NUMERIC,
    INOUT average NUMERIC,
    INOUT result TEXT,
    VARIADIC list NUMERIC[])
AS $$
BEGIN

   SELECT 'FINAL:' || result INTO result;
   SELECT INTO total SUM(list[i])
   FROM generate_subscripts(list, 1) g(i);

   SELECT INTO average AVG(list[i])
   FROM generate_subscripts(list, 1) g(i);

END; $$
LANGUAGE pluxsql;

-- Named arguments
CREATE OR REPLACE PROCEDURE proc_namedargs(
    IN inp INT,
    INOUT total NUMERIC,
    INOUT average NUMERIC,
    INOUT result TEXT)
AS $$
BEGIN

   RAISE NOTICE 'IN PASSED: %', inp;
   SELECT 'FINAL:' || result INTO result;                                                                                                                       total := 999;                                                                                                                                                average := 99;
END; $$
LANGUAGE pluxsql;

-- Mix of IN, OUT, INOUT and Variadic
CREATE OR REPLACE PROCEDURE proc_namedargs_var(
    IN inp1 INT,
	IN inp2 INT,
	INOUT inout1 TEXT,
	INOUT out1 INT,
    VARIADIC list INT[])
AS $$
DECLARE  sum INT;
BEGIN
out1 := 5;
SELECT INTO sum SUM(list[i])
FROM generate_subscripts(list, 1) g(i);
RAISE NOTICE 'INPUT-1: % INPUT-2: % VARSUM: %', inp1, inp2, sum;
SELECT 'FINAL : ' || inout1 INTO inout1;
END; $$
LANGUAGE pluxsql;

CREATE OR REPLACE PROCEDURE proc_varargs_inout2(
    INOUT result TEXT,
    INOUT total NUMERIC,
    INOUT average NUMERIC,
    IN inp INT,
    VARIADIC list NUMERIC[])
AS $$
BEGIN

   RAISE NOTICE 'IN PASSED: %', inp;
   SELECT 'FINAL:' || result INTO result;
   SELECT INTO total SUM(list[i])
   FROM generate_subscripts(list, 1) g(i);

   SELECT INTO average AVG(list[i])
   FROM generate_subscripts(list, 1) g(i);

END; $$
LANGUAGE pluxsql;

CREATE OR REPLACE PROCEDURE proc_varargs_inout3(
    INOUT total NUMERIC,
    INOUT average NUMERIC,
    INOUT result TEXT,
    IN inp INT,
    VARIADIC list NUMERIC[])
AS $$
BEGIN

   RAISE NOTICE 'IN PASSED: %', inp;
   SELECT 'FINAL:' || result INTO result;
   SELECT INTO total SUM(list[i])
   FROM generate_subscripts(list, 1) g(i);

   SELECT INTO average AVG(list[i])
   FROM generate_subscripts(list, 1) g(i);

END; $$
LANGUAGE pluxsql;

-- Function overload

CREATE PROCEDURE proc_namedargs_overload(
    IN inp INT)
AS $$
BEGIN

   RAISE NOTICE 'IN PASSED INT: %', inp;
END; $$
LANGUAGE pluxsql;

CREATE PROCEDURE proc_namedargs_overload(
    IN inp NUMERIC)
AS $$
BEGIN

   RAISE NOTICE 'IN PASSED NUMERIC: %', inp;
END; $$
LANGUAGE pluxsql;


-- Before distribution
CALL insert_data(1);
CALL insert_data_out(2, 'WHYTHISARG');
SELECT insert_data_out_fn(3);
-- Return the average and the sum of 2, 8, 20
CALL proc_varargs(1, 1, 1, 2, 8, 20);
CALL proc_varargs_inout(1, 1, 1, 'TESTING IN/OUT/VAR ARGUMENTS'::text, 2, 8, 20);
CALL proc_varargs_inout(2, 1, 1, to_char(99,'FM99'), 2, 8, 20);
CALL proc_varargs_inout(3, 1, 1, TRIM( BOTH FROM ' TEST COERCE_SQL_SYNTAX    '), 2, 8, 20);
CALL proc_namedargs(total=>3, result=>'NAMED ARGS'::text, average=>2::NUMERIC, inp=>4);
CALL proc_namedargs_var(inout1=> 'INOUT THIRD ARGUMENT'::text, out1=>4, inp2=>2, inp1=>1, variadic list=>'{9, 9, 9}');
CALL proc_varargs_inout2('IN OUT', 1, 1, 5, 2, 8, 20);
CALL proc_varargs_inout3(1, 1, 'IN OUT', 6, 2, 8, 20);
CALL proc_namedargs_overload(3);
CALL proc_namedargs_overload(4.0);
CALL proc_namedargs_overload(inp=>5);
CALL proc_namedargs_overload(inp=>6.0);

-- Distribute the table, procedure and function
SELECT create_distributed_table('PRCTBL', 'VAL', COLOCATE_WITH := 'NONE');

SELECT create_distributed_function(
  'INSERT_DATA(INT)', 'ARG1',
  COLOCATE_WITH := 'PRCTBL'
);

SELECT create_distributed_function(
  'INSERT_DATA_OUT(INT, text)', 'VAL',
  COLOCATE_WITH := 'PRCTBL'
);

SELECT create_distributed_function(
  'INSERT_DATA_OUT_FN(INT)', 'VAL',
  COLOCATE_WITH := 'PRCTBL'
);

SELECT create_distributed_function(
  'PROC_VARARGS(INT, NUMERIC, NUMERIC, NUMERIC[])', 'INP',
  COLOCATE_WITH := 'PRCTBL'
);

SELECT create_distributed_function(
  'PROC_VARARGS_INOUT(INT, NUMERIC, NUMERIC, TEXT, NUMERIC[])', 'INP',
  COLOCATE_WITH := 'PRCTBL'
);

SELECT create_distributed_function(
  'PROC_NAMEDARGS(INT, NUMERIC, NUMERIC, TEXT)', 'INP',
  COLOCATE_WITH := 'PRCTBL'
);

SELECT create_distributed_function(
  'PROC_NAMEDARGS_VAR(INT, INT, TEXT, int, INT[])', 'INP1',
  COLOCATE_WITH := 'PRCTBL'
);

SELECT create_distributed_function(
  'PROC_VARARGS_INOUT2(TEXT, NUMERIC, NUMERIC, INT, NUMERIC[])', 'INP',
  COLOCATE_WITH := 'PRCTBL'
);

SELECT create_distributed_function(
  'PROC_VARARGS_INOUT3(NUMERIC, NUMERIC, text, INT, NUMERIC[])', 'INP',
  COLOCATE_WITH := 'PRCTBL'
);

 SELECT create_distributed_function(
   'PROC_NAMEDARGS_OVERLOAD(INT)', 'INP',
   COLOCATE_WITH := 'PRCTBL'
);

SELECT create_distributed_function(
   'PROC_NAMEDARGS_OVERLOAD(NUMERIC)', 'INP',
   COLOCATE_WITH := 'PRCTBL'
);

CREATE TABLE test_proc_table (a int);

create or replace procedure proc_pushdown(dist_key integer, INOUT created int4[], INOUT res_out text)
language pluxsql
as $$
DECLARE
    res INT := 0;
begin
    INSERT INTO ux14.test_proc_table VALUES (dist_key);
    SELECT count(*) INTO res FROM ux14.test_proc_table;
    created := created || res;
    PERFORM array_prepend(res, created);
    res_out := res::text;
    commit;
end;$$;

-- show the behaviour before distributing
CALL proc_pushdown(1, NULL, NULL);
CALL proc_pushdown(1, ARRAY[2000,1], 'AAAA');

-- make sure that metadata is synced
SELECT bool_and(hasmetadata) FROM ux_dist_node WHERE nodeport IN (:WORKER_1_PORT, :WORKER_2_PORT);

SELECT create_distributed_table('TEST_PROC_TABLE', 'A');
SELECT create_distributed_function('PROC_PUSHDOWN(INTEGER, INT4[], TEXT)', 'DIST_KEY', 'TEST_PROC_TABLE' );

-- pushdown procedures with OUT parameters
SET client_min_messages TO DEBUG1;
CALL proc_pushdown(1, NULL, NULL);
CALL proc_pushdown(1, ARRAY[2000,1], 'AAAA');
CALL insert_data(4);
CALL insert_data_out(5, 'WHYTHISARG');
SELECT insert_data_out_fn(6);
-- Return the average and the sum of 2, 8, 20
CALL proc_varargs(1, 1, 1, 2, 8, 20);
CALL proc_varargs_inout(1, 1, 1, 'TESTING IN/OUT/VAR ARGUMENTS'::text, 2, 8, 20);
CALL proc_varargs_inout(2, 1, 1, to_char(99,'FM99'), 2, 8, 20);
CALL proc_varargs_inout(3, 1, 1, TRIM( BOTH FROM ' TEST COERCE_SQL_SYNTAX    '), 2, 8, 20);
CALL proc_namedargs(total=>3, result=>'NAMED ARGS'::text, average=>2::NUMERIC, inp=>4);
CALL proc_namedargs_var(inout1=> 'INOUT THIRD ARGUMENT'::text, out1=>4, inp2=>2, inp1=>1, variadic list=>'{9, 9, 9}');
CALL proc_varargs_inout2('IN OUT', 1, 1, 5, 2, 8, 20);
CALL proc_varargs_inout3(1, 1, 'IN OUT', 6, 2, 8, 20);
CALL proc_namedargs_overload(3);
CALL proc_namedargs_overload(4.0);
CALL proc_namedargs_overload(inp=>5);
CALL proc_namedargs_overload(inp=>6.0);
RESET client_min_messages;


-- ALTER STATISTICS .. OWNER TO CURRENT_ROLE
CREATE TABLE st1 (a int, b int);
CREATE STATISTICS role_s1 ON a, b FROM st1;
SELECT create_distributed_table('ST1','A');
ALTER STATISTICS role_s1 OWNER TO CURRENT_ROLE;
CREATE ROLE role_1 WITH LOGIN SUPERUSER;
ALTER STATISTICS role_s1 OWNER TO CURRENT_ROLE;
SELECT run_command_on_workers($$SELECT rolname FROM ux_roles WHERE oid IN (SELECT stxowner FROM ux_statistic_ext WHERE stxname LIKE 'ROLE\_S1%');$$);
SET ROLE role_1;
ALTER STATISTICS role_s1 OWNER TO CURRENT_ROLE;
SELECT run_command_on_workers($$SELECT rolname FROM ux_roles WHERE oid IN (SELECT stxowner FROM ux_statistic_ext WHERE stxname LIKE 'ROLE\_S1%');$$);
SET ROLE uxdb;
ALTER STATISTICS role_s1 OWNER TO CURRENT_USER;
SELECT run_command_on_workers($$SELECT rolname FROM ux_roles WHERE oid IN (SELECT stxowner FROM ux_statistic_ext WHERE stxname LIKE 'ROLE\_S1%');$$);
SET ROLE to 'NONE';
ALTER STATISTICS role_s1 OWNER TO CURRENT_ROLE;
SELECT run_command_on_workers($$SELECT rolname FROM ux_roles WHERE oid IN (SELECT stxowner FROM ux_statistic_ext WHERE stxname LIKE 'ROLE\_S1%');$$);
create TABLE test_jsonb_subscript (
       id int,
       test_json jsonb
);

SELECT create_distributed_table('TEST_JSONB_SUBSCRIPT', 'ID');

insert into test_jsonb_subscript values
(1, '{}'), -- empty jsonb
(2, '{"KEY": "VALUE"}'); -- jsonb with data

-- update empty jsonb
update test_jsonb_subscript set test_json['A'] = '1' where id = 1;
select * from test_jsonb_subscript ORDER BY 1,2;

-- update jsonb with some data
update test_jsonb_subscript set test_json['A'] = '1' where id = 2;
select * from test_jsonb_subscript ORDER BY 1,2;

-- replace jsonb
update test_jsonb_subscript set test_json['A'] = '"TEST"';
select * from test_jsonb_subscript ORDER BY 1,2;

-- replace by object
update test_jsonb_subscript set test_json['A'] = '{"B": 1}'::jsonb;
select * from test_jsonb_subscript ORDER BY 1,2;

-- replace by array
update test_jsonb_subscript set test_json['A'] = '[1, 2, 3]'::jsonb;
select * from test_jsonb_subscript ORDER BY 1,2;

-- use jsonb subscription in where clause
select * from test_jsonb_subscript where test_json['KEY'] = '"VALUE"' ORDER BY 1,2;
select * from test_jsonb_subscript where test_json['KEY_DOESNT_EXISTS'] = '"VALUE"' ORDER BY 1,2;
select * from test_jsonb_subscript where test_json['KEY'] = '"WRONG_VALUE"' ORDER BY 1,2;

-- NULL
update test_jsonb_subscript set test_json[NULL] = '1';
update test_jsonb_subscript set test_json['ANOTHER_KEY'] = NULL;
select * from test_jsonb_subscript ORDER BY 1,2;

-- NULL as jsonb source
insert into test_jsonb_subscript values (3, NULL);
update test_jsonb_subscript set test_json['a'] = '1' where id = 3;
select * from test_jsonb_subscript ORDER BY 1,2;

update test_jsonb_subscript set test_json = NULL where id = 3;
update test_jsonb_subscript set test_json[0] = '1';
select * from test_jsonb_subscript ORDER BY 1,2;

-- JOIN ALIAS
CREATE TABLE J1_TBL (
  i integer,
  j integer,
  t text
);
CREATE TABLE J2_TBL (
  i integer,
  k integer
);
INSERT INTO J1_TBL VALUES (1, 4, 'ONE');
INSERT INTO J1_TBL VALUES (2, 3, 'TWO');
INSERT INTO J1_TBL VALUES (3, 2, 'THREE');
INSERT INTO J1_TBL VALUES (4, 1, 'FOUR');
INSERT INTO J1_TBL VALUES (5, 0, 'FIVE');
INSERT INTO J1_TBL VALUES (6, 6, 'SIX');
INSERT INTO J1_TBL VALUES (7, 7, 'SEVEN');
INSERT INTO J1_TBL VALUES (8, 8, 'EIGHT');
INSERT INTO J1_TBL VALUES (0, NULL, 'ZERO');
INSERT INTO J2_TBL VALUES (1, -1);
INSERT INTO J2_TBL VALUES (2, 2);
INSERT INTO J2_TBL VALUES (3, -3);
INSERT INTO J2_TBL VALUES (2, 4);
INSERT INTO J2_TBL VALUES (5, -5);
INSERT INTO J2_TBL VALUES (5, -5);
INSERT INTO J2_TBL VALUES (0, NULL);

SELECT create_distributed_table('J1_TBL','I');
SELECT create_distributed_table('J2_TBL','I');

-- test join using aliases
SELECT * FROM J1_TBL JOIN J2_TBL USING (i) WHERE J1_TBL.t = 'ONE' ORDER BY 1,2,3,4;  -- ok
SELECT * FROM J1_TBL JOIN J2_TBL USING (i) AS x WHERE J1_TBL.t = 'ONE' ORDER BY 1,2,3,4;  -- ok
SELECT * FROM (J1_TBL JOIN J2_TBL USING (i)) AS x WHERE J1_TBL.t = 'ONE' ORDER BY 1,2,3,4;  -- error
SELECT * FROM J1_TBL JOIN J2_TBL USING (i) AS x WHERE x.i = 1 ORDER BY 1,2,3,4;  -- ok
SELECT * FROM J1_TBL JOIN J2_TBL USING (i) AS x WHERE x.t = 'ONE' ORDER BY 1,2,3,4;  -- error
SELECT * FROM (J1_TBL JOIN J2_TBL USING (i) AS x) AS xx WHERE x.i = 1 ORDER BY 1,2,3,4;  -- error (XXX could use better hint)
SELECT * FROM J1_TBL a1 JOIN J2_TBL a2 USING (i) AS a1 ORDER BY 1,2,3,4;  -- error
SELECT x.* FROM J1_TBL JOIN J2_TBL USING (i) AS x WHERE J1_TBL.t = 'ONE' ORDER BY 1;
SELECT ROW(x.*) FROM J1_TBL JOIN J2_TBL USING (i) AS x WHERE J1_TBL.t = 'ONE' ORDER BY 1;
SELECT * FROM J1_TBL JOIN J2_TBL USING (i) AS x WHERE x.i > 1 ORDER BY 1,2,3,4;
-- ORDER BY is not supported for json and this returns 1 row, so it is okay.
SELECT row_to_json(x.*) FROM J1_TBL JOIN J2_TBL USING (i) AS x WHERE J1_TBL.t = 'ONE';

-- we don't support REINDEX TABLE queries on distributed partitioned tables
CREATE TABLE dist_part_table (a int) PARTITION BY RANGE (a);
CREATE TABLE dist_part_table_1 PARTITION OF dist_part_table FOR VALUES FROM (1) TO (5);
CREATE TABLE dist_part_table_2 PARTITION OF dist_part_table FOR VALUES FROM (5) TO (10);
SELECT create_distributed_table('DIST_PART_TABLE', 'A');
CREATE INDEX dist_part_idx ON dist_part_table(a);

REINDEX TABLE dist_part_table;

-- but we support REINDEXing partitions
REINDEX TABLE dist_part_table_1;

-- test if we error with CTEs with search clauses
CREATE TABLE graph0(f INT, t INT, label TEXT);
SELECT create_distributed_table('GRAPH0', 'F');

INSERT INTO graph0 VALUES (1, 2, 'ARC 1 -> 2'),
    (1, 3, 'ARC 1 -> 3'), (2, 3, 'ARC 2 -> 3'),
    (1, 4, 'ARC 1 -> 4'), (4, 5, 'ARC 4 -> 5');

WITH RECURSIVE search_graph(f, t, label) AS (
    SELECT * FROM graph0 g WHERE f = 1
    UNION ALL
    SELECT g.*
        FROM graph0 g, search_graph sg
        WHERE g.f = sg.t and  g.f = 1
) SEARCH DEPTH FIRST BY f, t SET seq
SELECT * FROM search_graph ORDER BY seq;

WITH RECURSIVE search_graph(f, t, label) AS (
    SELECT * FROM graph0 g WHERE f = 1
    UNION ALL
    SELECT g.*
        FROM graph0 g, search_graph sg
        WHERE g.f = sg.t and  g.f = 1
) SEARCH DEPTH FIRST BY f, t SET seq
DELETE FROM graph0 WHERE t IN (SELECT t FROM search_graph ORDER BY seq);

CREATE TABLE graph1(f INT, t INT, label TEXT);
SELECT create_reference_table('graph1');

INSERT INTO graph1 VALUES (1, 2, 'ARC 1 -> 2'),
    (1, 3, 'ARC 1 -> 3'), (2, 3, 'ARC 2 -> 3'),
    (1, 4, 'ARC 1 -> 4'), (4, 5, 'ARC 4 -> 5');

WITH RECURSIVE search_graph(f, t, label) AS (
    SELECT * FROM graph1 g WHERE f = 1
    UNION ALL
    SELECT g.*
        FROM graph1 g, search_graph sg
        WHERE g.f = sg.t and  g.f = 1
) SEARCH DEPTH FIRST BY f, t SET seq
SELECT * FROM search_graph ORDER BY seq;

WITH RECURSIVE search_graph(f, t, label) AS (
    SELECT * FROM graph1 g WHERE f = 1
    UNION ALL
    SELECT g.*
        FROM graph1 g, search_graph sg
        WHERE g.f = sg.t and  g.f = 1
) SEARCH DEPTH FIRST BY f, t SET seq
DELETE FROM graph1 WHERE t IN (SELECT t FROM search_graph ORDER BY seq);


SELECT * FROM (
    WITH RECURSIVE search_graph(f, t, label) AS (
        SELECT *
        FROM graph0 g
        WHERE f = 1
        UNION ALL SELECT g.*
        FROM graph0 g, search_graph sg
        WHERE g.f = sg.t AND g.f = 1
    ) SEARCH DEPTH FIRST BY f, t SET seq
    SELECT * FROM search_graph ORDER BY seq
) as foo;

--
-- https://github.com/uxmppdata/uxmpp/issues/5258
--
CREATE TABLE nummultirange_test (nmr NUMMULTIRANGE) USING columnar;
INSERT INTO nummultirange_test VALUES('{}');
INSERT INTO nummultirange_test VALUES('{[,)}');
INSERT INTO nummultirange_test VALUES('{[3,]}');
INSERT INTO nummultirange_test VALUES('{[, 5)}');
INSERT INTO nummultirange_test VALUES(nummultirange());
INSERT INTO nummultirange_test VALUES(nummultirange(variadic '{}'::numrange[]));
INSERT INTO nummultirange_test VALUES(nummultirange(numrange(1.1, 2.2)));
INSERT INTO nummultirange_test VALUES('{EMPTY}');
INSERT INTO nummultirange_test VALUES(nummultirange(numrange(1.7, 1.7, '[]'), numrange(1.7, 1.9)));
INSERT INTO nummultirange_test VALUES(nummultirange(numrange(1.7, 1.7, '[]'), numrange(1.9, 2.1)));

create table nummultirange_test2(nmr nummultirange) USING columnar;
INSERT INTO nummultirange_test2 VALUES('{[, 5)}');
INSERT INTO nummultirange_test2 VALUES(nummultirange(numrange(1.1, 2.2)));
INSERT INTO nummultirange_test2 VALUES(nummultirange(numrange(1.1, 2.2)));
INSERT INTO nummultirange_test2 VALUES(nummultirange(numrange(1.1, 2.2,'()')));
INSERT INTO nummultirange_test2 VALUES('{}');
select * from nummultirange_test2 where nmr = '{}';
select * from nummultirange_test2 where nmr = nummultirange(numrange(1.1, 2.2));
select * from nummultirange_test2 where nmr = nummultirange(numrange(1.1, 2.3));

set enable_nestloop=t;
set enable_hashjoin=f;
set enable_mergejoin=f;
select * from nummultirange_test natural join nummultirange_test2 order by nmr;

-- verify that recreating distributed procedures with OUT param gets propagated to workers
CREATE OR REPLACE PROCEDURE proc_with_out_param(IN parm1 date, OUT parm2 int)
  LANGUAGE SQL
AS $$
    SELECT 1;
$$;

-- this should error out
SELECT create_distributed_function('PROC_WITH_OUT_PARAM(date,int)');
-- this should work
SELECT create_distributed_function('PROC_WITH_OUT_PARAM(date)');

SET client_min_messages TO ERROR;
CREATE ROLE r1;
SELECT 1 FROM run_command_on_workers($$CREATE ROLE r1;$$);
GRANT EXECUTE ON PROCEDURE proc_with_out_param TO r1;
SELECT 1 FROM run_command_on_workers($$GRANT EXECUTE ON PROCEDURE proc_with_out_param TO r1;$$);
RESET client_min_messages;

CREATE OR REPLACE PROCEDURE proc_with_out_param(IN parm1 date, OUT parm2 int)
  LANGUAGE SQL
AS $$
    SELECT 2;
$$;

SELECT count(*) FROM
  (SELECT result FROM
    run_command_on_workers($$select row(ux_proc.pronargs, ux_proc.proargtypes, ux_proc.prosrc, ux_proc.proowner) from ux_proc where proname = 'PROC_WITH_OUT_PARAM';$$)
    UNION  select row(ux_proc.pronargs, ux_proc.proargtypes, ux_proc.prosrc, ux_proc.proowner)::text from ux_proc where proname = 'PROC_WITH_OUT_PARAM')
  as test;

set client_min_messages to error;
drop schema ux14 cascade;

create schema ux14;
set search_path to ux14;

select 1 from uxmpp_add_node('localhost',:MASTER_PORT,groupid=>0);

-- test adding foreign table to metadata with the guc
-- will test truncating foreign tables later
CREATE TABLE foreign_table_test (id integer NOT NULL, data text, a bigserial);
INSERT INTO foreign_table_test VALUES (1, 'TEXT_TEST');
SELECT uxmpp_add_local_table_to_metadata('FOREIGN_TABLE_TEST');
CREATE EXTENSION uxdb_fdw;
CREATE SERVER foreign_server
        FOREIGN DATA WRAPPER uxdb_fdw
        OPTIONS (host 'localhost', port :'MASTER_PORT', dbname 'REGRESSION');
CREATE USER MAPPING FOR CURRENT_USER
        SERVER foreign_server
        OPTIONS (user 'UXDB');
CREATE FOREIGN TABLE foreign_table (
        id integer NOT NULL,
        data text,
        a bigserial
)
        SERVER foreign_server
        OPTIONS (schema_name 'UX14', table_name 'FOREIGN_TABLE_TEST');
SELECT uxmpp_add_local_table_to_metadata('FOREIGN_TABLE');

SELECT count(*) FROM foreign_table;
TRUNCATE foreign_table;

-- test truncating foreign tables in the same statement with
-- other distributed tables

CREATE TABLE foreign_table_test_2 (id integer NOT NULL, data text, a bigserial);
CREATE FOREIGN TABLE foreign_table_2
(
    id integer NOT NULL,
    data text,
    a bigserial
)
        SERVER foreign_server
        OPTIONS (schema_name 'UX14', table_name 'FOREIGN_TABLE_TEST_2');

SELECT uxmpp_add_local_table_to_metadata('FOREIGN_TABLE_2');

CREATE TABLE dist_table_1(a int);
CREATE TABLE dist_table_2(a int);
CREATE TABLE dist_table_3(a int);

SELECT create_distributed_table('DIST_TABLE_1', 'A');
SELECT create_distributed_table('DIST_TABLE_2', 'A');
SELECT create_reference_table('DIST_TABLE_3');

TRUNCATE foreign_table, foreign_table_2;
TRUNCATE dist_table_1, foreign_table, dist_table_2, foreign_table_2, dist_table_3;
TRUNCATE dist_table_1, dist_table_2, foreign_table, dist_table_3;
TRUNCATE dist_table_1, foreign_table, foreign_table_2, dist_table_3;
TRUNCATE dist_table_1, foreign_table, foreign_table_2, dist_table_3, dist_table_2;

\c - - - :WORKER_1_PORT
set search_path to ux14;
-- verify the foreign table is truncated
SELECT count(*) FROM ux14.foreign_table;

-- should error out
TRUNCATE foreign_table;
\c - - - :MASTER_PORT
SET search_path TO ux14;
-- an example with CREATE TABLE LIKE, with statistics with expressions
CREATE TABLE ctlt1 (a text CHECK (length(a) > 2) PRIMARY KEY, b text);
CREATE STATISTICS ctlt1_expr_stat ON (a || b) FROM ctlt1;
CREATE TABLE ctlt_all (LIKE ctlt1 INCLUDING ALL);
SELECT create_distributed_table('CTLT1', 'A');
CREATE TABLE ctlt_all_2 (LIKE ctlt1 INCLUDING ALL);

CREATE TABLE compression_and_defaults (
    data text COMPRESSION LZ4 DEFAULT '"{}"'::text COLLATE "C" NOT NULL PRIMARY KEY,
    rev text
)
WITH (
    autovacuum_vacuum_scale_factor='0.01',
    fillfactor='75'
);

SELECT create_distributed_table('COMPRESSION_AND_DEFAULTS', 'DATA', COLOCATE_WITH:='NONE');

CREATE TABLE compression_and_generated_col (
    data text COMPRESSION LZ4 GENERATED ALWAYS AS (rev || '{]') STORED COLLATE "C" NOT NULL,
    rev text
)
WITH (
    autovacuum_vacuum_scale_factor='0.01',
    fillfactor='75'
);
SELECT create_distributed_table('COMPRESSION_AND_GENERATED_COL', 'REV', COLOCATE_WITH:='NONE');

-- See that it's enabling the binary option for logical replication
BEGIN;
SET LOCAL uxmpp.log_remote_commands TO ON;
SET LOCAL uxmpp.grep_remote_commands = '%CREATE SUBSCRIPTION%';
SELECT uxmpp_move_shard_placement(980042, 'localhost', :WORKER_1_PORT, 'localhost', :WORKER_2_PORT, shard_transfer_mode := 'FORCE_LOGICAL');
ROLLBACK;

-- See that it doesn't enable the binary option for logical replication if we
-- disable binary protocol.
BEGIN;
SET LOCAL uxmpp.log_remote_commands TO ON;
SET LOCAL uxmpp.grep_remote_commands = '%CREATE SUBSCRIPTION%';
SET LOCAL uxmpp.enable_binary_protocol = FALSE;
SELECT uxmpp_move_shard_placement(980042, 'localhost', :WORKER_1_PORT, 'localhost', :WORKER_2_PORT, shard_transfer_mode := 'FORCE_LOGICAL');
ROLLBACK;

DROP TABLE compression_and_defaults, compression_and_generated_col;

-- cleanup
set client_min_messages to error;
drop extension uxdb_fdw cascade;
drop schema ux14 cascade;
reset client_min_messages;
select 1 from uxmpp_remove_node('localhost',:MASTER_PORT);
