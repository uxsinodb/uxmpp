-- Test passing off function call to mx workers

CREATE SCHEMA multi_mx_function_call_delegation;
SET search_path TO multi_mx_function_call_delegation, public;
\set VERBOSITY terse

SET uxmpp.shard_replication_factor TO 2;

-- This table requires specific settings, create before getting into things
create table mx_call_dist_table_replica(id int, val int);
select CREATE_DISTRIBUTED_TABLE('MX_CALL_DIST_TABLE_REPLICA', 'ID');
insert into mx_call_dist_table_replica values (9,1),(8,2),(7,3),(6,4),(5,5);

SET uxmpp.shard_replication_factor TO 1;

--
-- Create tables and functions we want to use in tests
--
create table mx_call_dist_table_1(id int, val int);
select CREATE_DISTRIBUTED_TABLE('MX_CALL_DIST_TABLE_1', 'ID');
insert into mx_call_dist_table_1 values (3,1),(4,5),(9,2),(6,5),(3,5);

create table mx_call_dist_table_2(id int, val int);
select CREATE_DISTRIBUTED_TABLE('MX_CALL_DIST_TABLE_2', 'ID');
insert into mx_call_dist_table_2 values (1,1),(1,2),(2,2),(3,3),(3,4);

create table mx_call_dist_table_bigint(id bigint, val bigint);
select CREATE_DISTRIBUTED_TABLE('MX_CALL_DIST_TABLE_BIGINT', 'ID');
insert into mx_call_dist_table_bigint values (1,1),(1,2),(2,2),(3,3),(3,4);

create table mx_call_dist_table_ref(id int, val int);
select CREATE_REFERENCE_TABLE('MX_CALL_DIST_TABLE_REF');
insert into mx_call_dist_table_ref values (2,7),(1,8),(2,8),(1,8),(2,8);

create type mx_call_enum as enum ('A', 'S', 'D', 'F');
create table mx_call_dist_table_enum(id int, key mx_call_enum);
select CREATE_DISTRIBUTED_TABLE('MX_CALL_DIST_TABLE_ENUM', 'KEY');
insert into mx_call_dist_table_enum values (1,'S'),(2,'A'),(3,'D'),(4,'F');

CREATE FUNCTION squares(int) RETURNS SETOF RECORD
    AS $$ SELECT i, i * i FROM generate_series(1, $1) i $$
    LANGUAGE SQL;

CREATE FUNCTION mx_call_func(x int, INOUT y int)
LANGUAGE pluxsql AS $$
BEGIN
    -- groupid is 0 in coordinator and non-zero in workers, so by using it here
    -- we make sure the function is being executed in the worker.
    y := x + (select case groupid when 0 then 1 else 0 end from ux_dist_local_group);
    -- we also make sure that we can run distributed queries in the functions
    -- that are routed to the workers.
    y := y + (select sum(t1.val + t2.val) from multi_mx_function_call_delegation.mx_call_dist_table_1 t1 join multi_mx_function_call_delegation.mx_call_dist_table_2 t2 on t1.id = t2.id);
END;$$;

CREATE FUNCTION mx_call_func_bigint(x bigint, INOUT y bigint)
LANGUAGE pluxsql AS $$
BEGIN
    y := x + y * 2;
END;$$;

CREATE FUNCTION mx_call_func_bigint_force(x bigint, INOUT y bigint)
LANGUAGE pluxsql AS $$
BEGIN
    PERFORM multi_mx_function_call_delegation.mx_call_func_bigint(x, y);
END;$$;

-- create another function which verifies:
-- 1. we work fine with multiple return columns
-- 2. we work fine in combination with custom types
CREATE FUNCTION MX_CALL_FUNC_CUSTOM_TYPES(INOUT x mx_call_enum, INOUT y mx_call_enum)
LANGUAGE pluxsql AS $$
BEGIN
    y := x;
    x := (select case groupid when 0 then 'F' else 'S' end from ux_dist_local_group);
END;$$;

-- function which internally uses COPY protocol without remote execution
CREATE FUNCTION mx_call_func_copy(x int)
RETURNS bool
LANGUAGE pluxsql AS $$
BEGIN
    INSERT INTO multi_mx_function_call_delegation.mx_call_dist_table_1
    SELECT s,s FROM generate_series(100, 110) s;

    RETURN true;
END;$$;

-- Test that undistributed functions have no issue executing
select multi_mx_function_call_delegation.mx_call_func(2, 0);
select multi_mx_function_call_delegation.MX_CALL_FUNC_CUSTOM_TYPES('S', 'A');
select multi_mx_function_call_delegation.mx_call_copy(2);
select squares(4);

-- Same for unqualified name
select mx_call_func(2, 0);

-- Mark both functions as distributed ...
select CREATE_DISTRIBUTED_FUNCTION('mx_call_func(int,int)');
select CREATE_DISTRIBUTED_FUNCTION('mx_call_func_bigint(bigint,bigint)');
select CREATE_DISTRIBUTED_FUNCTION('MX_CALL_FUNC_CUSTOM_TYPES(mx_call_enum,mx_call_enum)');
select CREATE_DISTRIBUTED_FUNCTION('mx_call_func_copy(int)');
select CREATE_DISTRIBUTED_FUNCTION('squares(int)');


-- We still don't route them to the workers, because they aren't
-- colocated with any distributed tables.
SET client_min_messages TO DEBUG1;
select mx_call_func(2, 0);
select multi_mx_function_call_delegation.mx_call_func_bigint(4, 2);
select MX_CALL_FUNC_CUSTOM_TYPES('S', 'A');

-- Mark them as colocated with a table. Now we should route them to workers.
SELECT COLOCATE_PROC_WITH_TABLE('MX_CALL_FUNC', 'MX_CALL_DIST_TABLE_1'::REGCLASS, 1);
SELECT COLOCATE_PROC_WITH_TABLE('MX_CALL_FUNC_CUSTOM_TYPES', 'MX_CALL_DIST_TABLE_ENUM'::REGCLASS, 1);
SELECT COLOCATE_PROC_WITH_TABLE('SQUARES', 'MX_CALL_DIST_TABLE_2'::REGCLASS, 0);

select CREATE_DISTRIBUTED_FUNCTION('mx_call_func_bigint(bigint,bigint)', 'x',
                                   colocate_with := 'mx_call_dist_table_bigint');

-- set up a force_delegation function
select CREATE_DISTRIBUTED_FUNCTION('mx_call_func_bigint_force(bigint,bigint)', 'x',
                                   colocate_with := 'mx_call_dist_table_2',
                                   force_delegation := true);

select mx_call_func(2, 0);
select mx_call_func_bigint(4, 2);
select MX_CALL_FUNC_CUSTOM_TYPES('S', 'A');
select squares(4);
select multi_mx_function_call_delegation.mx_call_func(2, 0);
select multi_mx_function_call_delegation.MX_CALL_FUNC_CUSTOM_TYPES('S', 'A');

SET uxmpp.enable_binary_protocol = TRUE;
select MX_CALL_FUNC_CUSTOM_TYPES('S', 'A');
select multi_mx_function_call_delegation.MX_CALL_FUNC_CUSTOM_TYPES('S', 'A');
RESET uxmpp.enable_binary_protocol;

-- We don't allow distributing calls inside transactions
begin;
select mx_call_func(2, 0);
commit;

-- Drop the table colocated with MX_CALL_FUNC_CUSTOM_TYPES. Now it shouldn't
-- be routed to workers anymore.
SET client_min_messages TO NOTICE;
drop table mx_call_dist_table_enum;
SET client_min_messages TO DEBUG1;
select MX_CALL_FUNC_CUSTOM_TYPES('S', 'A');

-- Make sure we do bounds checking on distributed argument index
-- This also tests that we have cache invalidation for ux_dist_object updates
SELECT COLOCATE_PROC_WITH_TABLE('MX_CALL_FUNC', 'MX_CALL_DIST_TABLE_1'::REGCLASS, -1);
select mx_call_func(2, 0);
SELECT COLOCATE_PROC_WITH_TABLE('MX_CALL_FUNC', 'MX_CALL_DIST_TABLE_1'::REGCLASS, 2);
select mx_call_func(2, 0);

-- We don't currently support colocating with reference tables
SELECT COLOCATE_PROC_WITH_TABLE('MX_CALL_FUNC', 'MX_CALL_DIST_TABLE_REF'::REGCLASS, 1);
select mx_call_func(2, 0);

-- We don't currently support colocating with replicated tables
SELECT COLOCATE_PROC_WITH_TABLE('MX_CALL_FUNC', 'MX_CALL_DIST_TABLE_REPLICA'::REGCLASS, 1);
select mx_call_func(2, 0);
SET client_min_messages TO NOTICE;
drop table mx_call_dist_table_replica;
SET client_min_messages TO DEBUG1;

SELECT COLOCATE_PROC_WITH_TABLE('MX_CALL_FUNC', 'MX_CALL_DIST_TABLE_1'::REGCLASS, 1);

-- Test table returning functions.
CREATE FUNCTION MX_CALL_FUNC_TBL(x int)
RETURNS TABLE (p0 int, p1 int)
LANGUAGE pluxsql AS $$
BEGIN
    INSERT INTO multi_mx_function_call_delegation.mx_call_dist_table_1 VALUES (x, -1), (x+1, 4);
    UPDATE multi_mx_function_call_delegation.mx_call_dist_table_1 SET val = val+1 WHERE id >= x;
    UPDATE multi_mx_function_call_delegation.mx_call_dist_table_1 SET val = val-1 WHERE id >= x;
    RETURN QUERY
        SELECT id, val
        FROM multi_mx_function_call_delegation.mx_call_dist_table_1 t
        WHERE id >= x
        ORDER BY 1, 2;
END;$$;

-- before distribution ...
select MX_CALL_FUNC_TBL(10);
-- after distribution ...
select CREATE_DISTRIBUTED_FUNCTION('MX_CALL_FUNC_TBL(int)', '$1', 'mx_call_dist_table_1');
select MX_CALL_FUNC_TBL(20);

-- Test that we properly propagate errors raised from procedures.
CREATE FUNCTION mx_call_func_raise(x int)
RETURNS void LANGUAGE pluxsql AS $$
BEGIN
    RAISE WARNING 'warning';
    RAISE EXCEPTION 'error';
END;$$;
select CREATE_DISTRIBUTED_FUNCTION('mx_call_func_raise(int)', '$1', 'mx_call_dist_table_1');
\set VERBOSITY terse
select mx_call_func_raise(2);
\set VERBOSITY default
-- Don't push-down when doing INSERT INTO ... SELECT func();
SET client_min_messages TO ERROR;
CREATE TABLE test (x int primary key);
SELECT CREATE_DISTRIBUTED_TABLE('TEST','X');

CREATE OR REPLACE FUNCTION delegated_function(a int)
RETURNS int
LANGUAGE pluxsql
AS $function$
DECLARE
BEGIN
    INSERT INTO multi_mx_function_call_delegation.test VALUES (a);
    INSERT INTO multi_mx_function_call_delegation.test VALUES (a + 1);
    RETURN a+2;
END;
$function$;

SELECT CREATE_DISTRIBUTED_FUNCTION('delegated_function(int)', 'a');

SET client_min_messages TO DEBUG1;
INSERT INTO test SELECT delegated_function(1);

-- Don't push down in subqueries or CTEs.
SELECT * FROM test WHERE not exists(
    SELECT delegated_function(4)
);

WITH r AS (
    SELECT delegated_function(7)
) SELECT * FROM test WHERE (SELECT count(*)=0 FROM r);

WITH r AS (
    SELECT delegated_function(10)
), t AS (
    SELECT count(*) c FROM r
) SELECT * FROM test, t WHERE t.c=0;

WITH r AS (
    SELECT count(*) FROM test
), s AS (
    SELECT delegated_function(13)
), t AS (
    SELECT count(*) c FROM s
) SELECT * FROM test, r, t WHERE t.c=0;

-- Test that we don't propagate to non-metadata worker nodes
SET client_min_messages TO WARNING;
select STOP_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
select STOP_METADATA_SYNC_TO_NODE('localhost', :WORKER_2_PORT);
SET client_min_messages TO DEBUG1;
select mx_call_func(2, 0);
SET client_min_messages TO NOTICE;
select START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
select START_METADATA_SYNC_TO_NODE('localhost', :WORKER_2_PORT);

-- STOP_METADATA_SYNC_TO_NODE()/START_METADATA_SYNC_TO_NODE() might make
-- worker backend caches inconsistent. Reconnect to coordinator to use
-- new worker connections, hence new backends.
\c - - - :MASTER_PORT
\set VERBOSITY terse
SET search_path to multi_mx_function_call_delegation, public;
SET client_min_messages TO DEBUG1;
SET uxmpp.shard_replication_factor = 1;

--
-- Test non-const parameter values
--
CREATE FUNCTION mx_call_add(int, int) RETURNS int
    AS 'select $1 + $2;' LANGUAGE SQL IMMUTABLE;
SELECT CREATE_DISTRIBUTED_FUNCTION('mx_call_add(int,int)', '$1');

-- subquery parameters cannot be pushed down
select mx_call_func((select x + 1 from mx_call_add(3, 4) x), 2);

-- volatile parameter cannot be pushed down
select mx_call_func(floor(random())::int, 2);

-- test forms we don't distribute
select mx_call_func(2, 0) where mx_call_func(0, 2) = 0;
select mx_call_func(2, 0), mx_call_func(0, 2);

-- regular call in FROM can be pushed down
select * from mx_call_func(2, 0);

-- prepared statement with 6 invocations to trigger generic plan
prepare call_func(int, int) as select $1 from mx_call_func($1, $2);
execute call_func(2, 0);
execute call_func(2, 0);
execute call_func(2, 0);
execute call_func(2, 0);
execute call_func(2, 0);
execute call_func(2, 0);

-- we do not delegate the call, but do push down the query
-- that result in remote execution from workers
select mx_call_func(id, 0) from mx_call_dist_table_1;
select mx_call_func(2, 0) from mx_call_dist_table_1 where id = 3;
select mx_call_func_copy(2) from mx_call_dist_table_1 where id = 3;

DO LANGUAGE PLUXSQL $$ BEGIN perform MX_CALL_FUNC_TBL(40); END; $$;
SELECT * FROM mx_call_dist_table_1 WHERE id >= 40 ORDER BY id, val;

-- Prepared statements. Repeat 8 times to test for generic plans
PREPARE call_plan (int, int) AS SELECT mx_call_func($1, $2);
EXECUTE call_plan(2, 0);
EXECUTE call_plan(2, 0);
EXECUTE call_plan(2, 0);
EXECUTE call_plan(2, 0);
EXECUTE call_plan(2, 0);
EXECUTE call_plan(2, 0);
EXECUTE call_plan(2, 0);
EXECUTE call_plan(2, 0);

\c - - - :WORKER_1_PORT
\set VERBOSITY terse
SET search_path TO multi_mx_function_call_delegation, public;
-- CREATE_DISTRIBUTED_FUNCTION is disallowed from worker nodes
select CREATE_DISTRIBUTED_FUNCTION('mx_call_func(int,int)');

-- show that functions can be delegated from worker nodes
SET client_min_messages TO DEBUG1;
SELECT mx_call_func(2, 0);

-- not delegated in a transaction block
BEGIN;
SELECT mx_call_func(2, 0);
END;

-- not delegated in a DO block
DO $$
BEGIN
  PERFORM mx_call_func(2, 0);
END;
$$ LANGUAGE pluxsql;

-- forced calls are delegated in a transaction block
BEGIN;
SELECT mx_call_func_bigint_force(4, 2);
END;

-- forced calls are delegated in a DO block
DO $$
BEGIN
  PERFORM * FROM mx_call_func_bigint_force(4, 2);
END;
$$ LANGUAGE pluxsql;

\c - - - :MASTER_PORT
\set VERBOSITY terse
SET search_path TO multi_mx_function_call_delegation, public;

RESET client_min_messages;
\set VERBOSITY terse
DROP SCHEMA multi_mx_function_call_delegation CASCADE;
