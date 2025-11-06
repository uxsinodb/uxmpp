-- Test passing off CALL to mx workers

create schema multi_mx_call;
set search_path to multi_mx_call, public;

-- Create worker-local tables to test procedure calls were routed

set uxmpp.shard_replication_factor to 2;

-- This table requires specific settings, create before getting into things
create table mx_call_dist_table_replica(id int, val int);
select CREATE_DISTRIBUTED_TABLE('MX_CALL_DIST_TABLE_REPLICA', 'ID');
insert into mx_call_dist_table_replica values (9,1),(8,2),(7,3),(6,4),(5,5);

set uxmpp.shard_replication_factor to 1;

--
-- Create tables and procedures we want to use in tests
--
create table MX_CALL_DIST_TABLE_1(id int, val int);
select CREATE_DISTRIBUTED_TABLE('MX_CALL_DIST_TABLE_1', 'ID');
insert into MX_CALL_DIST_TABLE_1 values (3,1),(4,5),(9,2),(6,5),(3,5);

create table MX_CALL_DIST_TABLE_2(id int, val int);
select CREATE_DISTRIBUTED_TABLE('MX_CALL_DIST_TABLE_2', 'ID');
insert into MX_CALL_DIST_TABLE_2 values (1,1),(1,2),(2,2),(3,3),(3,4);

create table MX_CALL_DIST_TABLE_BIGINT(id bigint, val bigint);
select CREATE_DISTRIBUTED_TABLE('MX_CALL_DIST_TABLE_BIGINT', 'ID');
insert into MX_CALL_DIST_TABLE_BIGINT values (1,1),(1,2),(2,2),(3,3),(3,4);

create table MX_CALL_DIST_TABLE_REF(id int, val int);
select CREATE_REFERENCE_TABLE('MX_CALL_DIST_TABLE_REF');
insert into MX_CALL_DIST_TABLE_REF values (2,7),(1,8),(2,8),(1,8),(2,8);

create type mx_call_enum as enum ('A', 'S', 'D', 'F');
create table MX_CALL_DIST_TABLE_ENUM(id int, key mx_call_enum);
select CREATE_DISTRIBUTED_TABLE('MX_CALL_DIST_TABLE_ENUM', 'KEY');
insert into MX_CALL_DIST_TABLE_ENUM values (1,'S'),(2,'A'),(3,'D'),(4,'F');

-- test that a distributed function can be colocated with a reference table
CREATE TABLE ref(groupid int);
SELECT CREATE_REFERENCE_TABLE('REF');

CREATE OR REPLACE PROCEDURE my_group_id_proc()
LANGUAGE pluxsql
SET search_path FROM CURRENT
AS $$
DECLARE
    gid int;
BEGIN
    SELECT GROUPID INTO gid
    FROM ux_dist_local_group;

    INSERT INTO ref(groupid) VALUES (gid);
END;
$$;

SELECT CREATE_DISTRIBUTED_FUNCTION('MY_GROUP_ID_PROC()', colocate_with := 'REF');

CALL my_group_id_proc();
CALL my_group_id_proc();
SELECT DISTINCT(groupid) FROM ref ORDER BY 1;
TRUNCATE TABLE ref;

-- test round robin task assignment policy uses different workers on consecutive procedure calls.
SET uxmpp.task_assignment_policy TO 'round-robin';
CALL my_group_id_proc();
CALL my_group_id_proc();
CALL my_group_id_proc();
SELECT DISTINCT(groupid) FROM ref ORDER BY 1;
TRUNCATE TABLE ref;

RESET uxmpp.task_assignment_policy;

CREATE PROCEDURE MX_CALL_PROC(x int, INOUT y int)
LANGUAGE pluxsql AS $$
BEGIN
    -- GROUPID is 0 in coordinator and non-zero in workers, so by using it here
    -- we make sure the procedure is being executed in the worker.
    y := x + (select case GROUPID when 0 then 1 else 0 end from ux_dist_local_group);
    -- we also make sure that we can run distributed queries in the procedures
    -- that are routed to the workers.
    y := y + (select sum(t1.val + t2.val) from multi_mx_call.MX_CALL_DIST_TABLE_1 t1 join multi_mx_call.MX_CALL_DIST_TABLE_2 t2 on t1.id = t2.id);
END;$$;

CREATE PROCEDURE MX_CALL_PROC_BIGINT(x bigint, INOUT y bigint)
LANGUAGE pluxsql AS $$
BEGIN
    y := x + y * 2;
END;$$;

-- create another procedure which verifies:
-- 1. we work fine with multiple return columns
-- 2. we work fine in combination with custom types
CREATE PROCEDURE MX_CALL_PROC_CUSTOM_TYPES(INOUT x mx_call_enum, INOUT y mx_call_enum)
LANGUAGE pluxsql AS $$
BEGIN
    y := x;
    x := (select case GROUPID when 0 then 'F' else 'S' end from ux_dist_local_group);
END;$$;

CREATE PROCEDURE MX_CALL_PROC_COPY(x int)
LANGUAGE pluxsql AS $$
BEGIN
    INSERT INTO multi_mx_call.MX_CALL_DIST_TABLE_1
    SELECT s,s FROM generate_series(100, 110) s;
END;$$;


-- Test that undistributed procedures have no issue executing
call multi_mx_call.MX_CALL_PROC(2, 0);
call multi_mx_call.MX_CALL_PROC_CUSTOM_TYPES('S', 'A');
call multi_mx_call.MX_CALL_PROC_COPY(2);

-- Same for unqualified names
call MX_CALL_PROC(2, 0);
call MX_CALL_PROC_CUSTOM_TYPES('S', 'A');

-- Mark both procedures as distributed ...
select CREATE_DISTRIBUTED_FUNCTION('MX_CALL_PROC(int,int)');
select CREATE_DISTRIBUTED_FUNCTION('MX_CALL_PROC_BIGINT(bigint,bigint)');
select CREATE_DISTRIBUTED_FUNCTION('MX_CALL_PROC_CUSTOM_TYPES(mx_call_enum,mx_call_enum)');
select CREATE_DISTRIBUTED_FUNCTION('MX_CALL_PROC_COPY(int)');

-- We still don't route them to the workers, because they aren't
-- colocated with any distributed tables.
SET client_min_messages TO DEBUG1;
call multi_mx_call.MX_CALL_PROC(2, 0);
call MX_CALL_PROC_BIGINT(4, 2);
call multi_mx_call.MX_CALL_PROC_CUSTOM_TYPES('S', 'A');
call multi_mx_call.MX_CALL_PROC_COPY(2);

-- Mark them as colocated with a table. Now we should route them to workers.
select COLOCATE_PROC_WITH_TABLE('MX_CALL_PROC', 'MX_CALL_DIST_TABLE_1'::regclass, 1);
select COLOCATE_PROC_WITH_TABLE('MX_CALL_PROC_BIGINT', 'MX_CALL_DIST_TABLE_BIGINT'::regclass, 1);
select COLOCATE_PROC_WITH_TABLE('MX_CALL_PROC_CUSTOM_TYPES', 'MX_CALL_DIST_TABLE_ENUM'::regclass, 1);
select COLOCATE_PROC_WITH_TABLE('MX_CALL_PROC_COPY', 'MX_CALL_DIST_TABLE_1'::regclass, 0);

call multi_mx_call.MX_CALL_PROC(2, 0);
call multi_mx_call.MX_CALL_PROC_CUSTOM_TYPES('S', 'A');
call MX_CALL_PROC(2, 0);
call MX_CALL_PROC_CUSTOM_TYPES('S', 'A');
call MX_CALL_PROC_COPY(2);

-- Test implicit cast of int to bigint
call MX_CALL_PROC_BIGINT(4, 2);

-- We don't allow distributing calls inside transactions
begin;
call multi_mx_call.MX_CALL_PROC(2, 0);
commit;

-- Drop the table colocated with MX_CALL_PROC_CUSTOM_TYPES. Now it shouldn't
-- be routed to workers anymore.
SET client_min_messages TO NOTICE;
drop table MX_CALL_DIST_TABLE_ENUM;
SET client_min_messages TO DEBUG1;
call multi_mx_call.MX_CALL_PROC_CUSTOM_TYPES('S', 'A');

-- Make sure we do bounds checking on distributed argument index
-- This also tests that we have cache invalidation for ux_dist_object updates
select COLOCATE_PROC_WITH_TABLE('MX_CALL_PROC', 'MX_CALL_DIST_TABLE_1'::regclass, -1);
call multi_mx_call.MX_CALL_PROC(2, 0);
select COLOCATE_PROC_WITH_TABLE('MX_CALL_PROC', 'MX_CALL_DIST_TABLE_1'::regclass, 2);
call multi_mx_call.MX_CALL_PROC(2, 0);

-- We support colocating with reference tables
select COLOCATE_PROC_WITH_TABLE('MX_CALL_PROC', 'MX_CALL_DIST_TABLE_REF'::regclass, NULL);
call multi_mx_call.MX_CALL_PROC(2, 0);

-- We don't currently support colocating with replicated tables
select COLOCATE_PROC_WITH_TABLE('MX_CALL_PROC', 'MX_CALL_DIST_TABLE_REPLICA'::regclass, 1);
call multi_mx_call.MX_CALL_PROC(2, 0);
SET client_min_messages TO NOTICE;
drop table mx_call_dist_table_replica;
SET client_min_messages TO DEBUG1;

select COLOCATE_PROC_WITH_TABLE('MX_CALL_PROC', 'MX_CALL_DIST_TABLE_1'::regclass, 1);

-- Test that we handle transactional constructs correctly inside a procedure
-- that is routed to the workers.
SET uxmpp.enable_metadata_sync TO OFF;
CREATE PROCEDURE MX_CALL_PROC_TX(x int) LANGUAGE pluxsql AS $$
BEGIN
    INSERT INTO multi_mx_call.MX_CALL_DIST_TABLE_1 VALUES (x, -1), (x+1, 4);
    COMMIT;
    UPDATE multi_mx_call.MX_CALL_DIST_TABLE_1 SET val = val+1 WHERE id >= x;
    ROLLBACK;
    -- Now do the final update!
    UPDATE multi_mx_call.MX_CALL_DIST_TABLE_1 SET val = val-1 WHERE id >= x;
END;$$;
RESET uxmpp.enable_metadata_sync;

-- before distribution ...
CALL multi_mx_call.MX_CALL_PROC_TX(10);
-- after distribution ...
select CREATE_DISTRIBUTED_FUNCTION('MX_CALL_PROC_TX(int)', '$1', 'MX_CALL_DIST_TABLE_1');
CALL multi_mx_call.MX_CALL_PROC_TX(20);
SELECT id, val FROM MX_CALL_DIST_TABLE_1 ORDER BY id, val;

-- Show that function delegation works from worker nodes as well
\c - - - :WORKER_1_PORT
SET search_path to multi_mx_call, public;
SET client_min_messages TO DEBUG1;
CALL multi_mx_call.MX_CALL_PROC_TX(9);

\c - - - :MASTER_PORT
SET search_path to multi_mx_call, public;
SET client_min_messages TO DEBUG1;

-- Test that we properly propagate errors raised from procedures.
CREATE PROCEDURE MX_CALL_PROC_RAISE(x int) LANGUAGE pluxsql AS $$
BEGIN
    RAISE WARNING 'warning';
    RAISE EXCEPTION 'error';
END;$$;
select CREATE_DISTRIBUTED_FUNCTION('MX_CALL_PROC_RAISE(int)', '$1', 'MX_CALL_DIST_TABLE_1');
\set VERBOSITY terse
call multi_mx_call.MX_CALL_PROC_RAISE(2);
\set VERBOSITY default

-- Test that we don't propagate to non-metadata worker nodes
SET client_min_messages TO WARNING;
select STOP_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
select STOP_METADATA_SYNC_TO_NODE('localhost', :WORKER_2_PORT);
SET client_min_messages TO DEBUG1;
call multi_mx_call.MX_CALL_PROC(2, 0);
SET client_min_messages TO NOTICE;
select START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
select START_METADATA_SYNC_TO_NODE('localhost', :WORKER_2_PORT);

-- STOP_METADATA_SYNC_TO_NODE()/START_METADATA_SYNC_TO_NODE() might make
-- worker backend caches inconsistent. Reconnect to coordinator to use
-- new worker connections, hence new backends.
\c - - - :MASTER_PORT
SET search_path to multi_mx_call, public;
SET client_min_messages TO DEBUG1;

--
-- Test non-const parameter values
--
CREATE FUNCTION MX_CALL_ADD(int, int) RETURNS int
    AS 'select $1 + $2;' LANGUAGE SQL IMMUTABLE;
SELECT CREATE_DISTRIBUTED_FUNCTION('MX_CALL_ADD(int,int)');

-- non-const distribution parameters cannot be pushed down
call multi_mx_call.MX_CALL_PROC(2, MX_CALL_ADD(3, 4));

-- non-const parameter can be pushed down
call multi_mx_call.MX_CALL_PROC(multi_mx_call.MX_CALL_ADD(3, 4), 2);

-- volatile parameter cannot be pushed down
call multi_mx_call.MX_CALL_PROC(floor(random())::int, 2);

reset client_min_messages;
\set VERBOSITY terse
drop schema multi_mx_call cascade;

