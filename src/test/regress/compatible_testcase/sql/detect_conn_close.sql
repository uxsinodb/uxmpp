--
-- UX15+ test as WL_SOCKET_CLOSED exposed for UX15+
--
SHOW server_version \gset
SELECT substring(:'server_version', '\d+')::int >= 15 AS SERVER_VERSION_GE_15
\gset
\if :SERVER_VERSION_GE_15
\else
\q
\endif

CREATE SCHEMA socket_close;
SET search_path TO socket_close;

CREATE OR REPLACE FUNCTION kill_all_cached_internal_conns(gpid bigint)
RETURNS bool LANGUAGE pluxsql
AS $function$
DECLARE
  killed_backend_ct int;
BEGIN
  -- kill all the cached backends on the workers
   WITH command AS (SELECT 'SELECT count(*) FROM (SELECT ux_terminate_backend(pid, 1000) FROM ux_stat_activity WHERE application_name ILIKE ''%uxmpp_internal gpid=' || gpid::text  ||''' AND pid !=ux_backend_pid()) as foo')
  SELECT sum(result::int) INTO killed_backend_ct FROM command JOIN LATERAL run_command_on_workers((SELECT * FROM command)) on (true);

  RETURN killed_backend_ct > 0;
END;
$function$;


SET uxmpp.shard_count TO 8;
SET uxmpp.shard_replication_factor TO 1;

CREATE TABLE socket_test_table(id bigserial, value text);
SELECT create_distributed_table('SOCKET_TEST_TABLE', 'ID');
INSERT INTO socket_test_table (value) SELECT i::text FROM generate_series(0,100)i;

-- first, simulate that we only have one cached connection per node
SET uxmpp.max_adaptive_executor_pool_size TO 1;
SET uxmpp.max_cached_conns_per_worker TO 1;
SELECT count(*) FROM socket_test_table;

-- kill all the cached backends on the workers initiated by the current gpid
select kill_all_cached_internal_conns(uxmpp_backend_gpid());

-- show that none remains
SELECT result FROM run_command_on_workers($$SELECT count(*) FROM (SELECT pid FROM ux_stat_activity WHERE query ilike '%SOCKET_TEST_TABLE%' AND pid !=ux_backend_pid()) as foo$$);

-- even though the cached connections closed, the execution recovers and establishes new connections
SELECT count(*) FROM socket_test_table;

-- now, use 16 connections per worker, we can still recover all connections
SET uxmpp.max_adaptive_executor_pool_size TO 16;
SET uxmpp.max_cached_conns_per_worker TO 16;
SET uxmpp.force_max_query_parallelization  TO ON;
SELECT count(*) FROM socket_test_table;

-- kill all the cached backends on the workers initiated by the current gpid
select kill_all_cached_internal_conns(uxmpp_backend_gpid());

SELECT count(*) FROM socket_test_table;

-- now, get back to sane defaults
SET uxmpp.max_adaptive_executor_pool_size TO 1;
SET uxmpp.max_cached_conns_per_worker TO 1;
SET uxmpp.force_max_query_parallelization  TO OFF;

-- we can recover for modification queries as well

-- single row INSERT
INSERT INTO socket_test_table VALUES (1);

-- kill all the cached backends on the workers initiated by the current gpid
select kill_all_cached_internal_conns(uxmpp_backend_gpid());

INSERT INTO socket_test_table VALUES (1);

-- single row UPDATE
UPDATE socket_test_table SET value = 15 WHERE id = 1;
-- kill all the cached backends on the workers initiated by the current gpid
select kill_all_cached_internal_conns(uxmpp_backend_gpid());
UPDATE socket_test_table SET value = 15 WHERE id = 1;

-- we cannot recover in a transaction block
BEGIN;
  SELECT count(*) FROM socket_test_table;

  -- kill all the cached backends on the workers initiated by the current gpid
  select kill_all_cached_internal_conns(uxmpp_backend_gpid());

  SELECT count(*) FROM socket_test_table;
ROLLBACK;


-- repartition joins also can recover
SET uxmpp.enable_repartition_joins TO on;
SET uxmpp.max_adaptive_executor_pool_size TO 1;
SET uxmpp.max_cached_conns_per_worker TO 1;
SELECT count(*) FROM socket_test_table t1 JOIN socket_test_table t2 USING(value);

-- kill all the cached backends on the workers initiated by the current gpid
select kill_all_cached_internal_conns(uxmpp_backend_gpid());

-- even though the cached connections closed, the execution recovers and establishes new connections
SELECT count(*) FROM socket_test_table t1 JOIN socket_test_table t2 USING(value);

-- also, recover insert .. select repartitioning
INSERT INTO socket_test_table SELECT value::bigint, value FROM socket_test_table;

-- kill all the cached backends on the workers initiated by the current gpid
select kill_all_cached_internal_conns(uxmpp_backend_gpid());

-- even though the cached connections closed, the execution recovers and establishes new connections
INSERT INTO socket_test_table SELECT value::bigint, value FROM socket_test_table;

-- also, recover with intermediate results
WITH cte_1 AS (SELECT * FROM socket_test_table LIMIT 1) SELECT count(*) FROM cte_1;

-- kill all the cached backends on the workers initiated by the current gpid
select kill_all_cached_internal_conns(uxmpp_backend_gpid());

-- even though the cached connections closed, the execution recovers and establishes new connections
WITH cte_1 AS (SELECT * FROM socket_test_table LIMIT 1) SELECT count(*) FROM cte_1;

-- although should have no difference, we can recover from the failures on the workers as well
\c - - - :WORKER_1_PORT
SET search_path TO socket_close;

SET uxmpp.max_adaptive_executor_pool_size TO 1;
SET uxmpp.max_cached_conns_per_worker TO 1;
SET uxmpp.force_max_query_parallelization  TO ON;
SELECT count(*) FROM socket_test_table;
-- kill all the cached backends on the workers initiated by the current gpid
select kill_all_cached_internal_conns(uxmpp_backend_gpid());
SELECT count(*) FROM socket_test_table;

\c - - - :MASTER_PORT

SET client_min_messages TO ERROR;
DROP SCHEMA socket_close CASCADE;
