--
-- SHARD_MOVE_DEFERRED_DELETE
--

SET UXMPP.NEXT_SHARD_ID TO 20000000;

SET UXMPP.SHARD_COUNT TO 6;
SET UXMPP.SHARD_REPLICATION_FACTOR TO 1;

CREATE SCHEMA SHARD_MOVE_DEFERRED_DELETE;
SET SEARCH_PATH TO SHARD_MOVE_DEFERRED_DELETE;

CREATE TABLE T1 ( ID INT PRIMARY KEY);
SELECT CREATE_DISTRIBUTED_TABLE('T1', 'ID');

-- BY COUNTING HOW OFTER WE SEE THE SPECIFIC SHARD ON ALL WORKERS WE CAN VERIFY IS THE SHARD IS THERE
SELECT RUN_COMMAND_ON_WORKERS($CMD$
    SELECT COUNT(*) FROM UX_CLASS WHERE RELNAME = 'T1_20000000';
$CMD$);

SELECT RUN_COMMAND_ON_WORKERS($CMD$
    SELECT COUNT(*) FROM UX_CLASS WHERE RELNAME = 'T1_20000001';
$CMD$);

-- MOVE SHARD
SELECT MASTER_MOVE_SHARD_PLACEMENT(20000000, 'localhost', :WORKER_1_PORT, 'localhost', :WORKER_2_PORT);

-- WE EXPECT THE SHARD TO BE ON BOTH WORKERS NOW
SELECT RUN_COMMAND_ON_WORKERS($CMD$
    SELECT COUNT(*) FROM UX_CLASS WHERE RELNAME = 'T1_20000000';
$CMD$);

-- MAKE SURE THIS CANNOT BE RUN IN A TRANSACTION
BEGIN;
CALL uxmpp_cleanup_orphaned_resources();
COMMIT;

-- EXECUTE DELAYED REMOVAL
CALL UXMPP_CLEANUP_ORPHANED_SHARDS();

-- execute delayed removal
CALL uxmpp_cleanup_orphaned_resources();
-- WE EXPECT THE SHARD TO BE ON ONLY THE SECOND WORKER
SELECT RUN_COMMAND_ON_WORKERS($CMD$
    SELECT COUNT(*) FROM UX_CLASS WHERE RELNAME = 'T1_20000000';
$CMD$);

SELECT MASTER_MOVE_SHARD_PLACEMENT(20000000, 'localhost', :WORKER_2_PORT, 'localhost', :WORKER_1_PORT);

-- WE EXPECT THE SHARD TO BE ON BOTH WORKERS NOW
SELECT RUN_COMMAND_ON_WORKERS($CMD$
    SELECT COUNT(*) FROM UX_CLASS WHERE RELNAME = 'T1_20000000';
$CMD$);

-- ENABLE AUTO DELETE
ALTER SYSTEM SET UXMPP.DEFER_SHARD_DELETE_INTERVAL TO 10;
SELECT UX_RELOAD_CONF();

-- SLEEP 1 SECOND TO GIVE VALGRIND ENOUGH TIME TO CLEAR TRANSACTIONS
SELECT UX_SLEEP(1);
SELECT public.wait_for_resource_cleanup();
-- WE EXPECT THE SHARD TO BE ON ONLY THE FIRST WORKER
SELECT RUN_COMMAND_ON_WORKERS($CMD$
    SELECT COUNT(*) FROM UX_CLASS WHERE RELNAME = 'T1_20000000';
$CMD$);

-- RESET TEST SUITE
ALTER SYSTEM SET UXMPP.DEFER_SHARD_DELETE_INTERVAL TO -1;
SELECT UX_RELOAD_CONF();

-- MOVE SHARD
SELECT MASTER_MOVE_SHARD_PLACEMENT(20000000, 'localhost', :WORKER_1_PORT, 'localhost', :WORKER_2_PORT);

-- WE EXPECT SHARD 0 TO BE ON BOTH WORKERS NOW
SELECT RUN_COMMAND_ON_WORKERS($CMD$
    SELECT COUNT(*) FROM UX_CLASS WHERE RELNAME = 'T1_20000000';
$CMD$);

-- MASTER_MOVE_SHARD_PLACEMENT AUTOMATICALLY CLEANS UP ORPHANED SHARDS IF
-- NEEDED.
SELECT MASTER_MOVE_SHARD_PLACEMENT(20000000, 'localhost', :WORKER_2_PORT, 'localhost', :WORKER_1_PORT);


-- when a move tx is aborted, there remains a shard on the target node
BEGIN;
SELECT master_move_shard_placement(20000000, 'localhost', :WORKER_1_PORT, 'localhost', :WORKER_2_PORT);
ROLLBACK;

-- see the cleanup record for the shard on the target node
-- https://github.com/uxmppdata/uxmpp/issues/6580
select object_name, object_type from ux_dist_cleanup where object_type = 1;

-- see the shard on both workers
SELECT run_command_on_workers($cmd$
    SELECT count(*) FROM ux_class WHERE relname = 'T1_20000000';
$cmd$);

-- clean it up
SELECT public.wait_for_resource_cleanup();

-- verify the shard is cleaned up
SELECT run_command_on_workers($cmd$
    SELECT count(*) FROM ux_class WHERE relname = 'T1_20000000';
$cmd$);

-- override the function for testing purpose
-- since it is extension owned function, propagate it to workers manually
create or replace function ux_catalog.uxmpp_local_disk_space_stats(OUT available_disk_size bigint, OUT total_disk_size bigint)
as $BODY$
begin
    select 20 into available_disk_size;
    select 8500 into total_disk_size;
end
$BODY$ language pluxsql;

\c - - - :WORKER_1_PORT
SET uxmpp.enable_metadata_sync TO OFF;
create or replace function ux_catalog.uxmpp_local_disk_space_stats(OUT available_disk_size bigint, OUT total_disk_size bigint)
as $BODY$
begin
    select 20 into available_disk_size;
    select 8500 into total_disk_size;
end
$BODY$ language pluxsql;

\c - - - :WORKER_2_PORT
SET uxmpp.enable_metadata_sync TO OFF;
create or replace function ux_catalog.uxmpp_local_disk_space_stats(OUT available_disk_size bigint, OUT total_disk_size bigint)
as $BODY$
begin
    select 20 into available_disk_size;
    select 8500 into total_disk_size;
end
$BODY$ language pluxsql;

\c - - - :MASTER_PORT

SET search_path TO shard_move_deferred_delete;

SELECT uxmpp_shard_cost_by_disk_size(20000001);

-- When there's not enough space the move should fail
SELECT master_move_shard_placement(20000001, 'localhost', :WORKER_2_PORT, 'localhost', :WORKER_1_PORT);


BEGIN;
-- when we disable the setting, the move should not give "not enough space" error
set uxmpp.check_available_space_before_move to false;
SELECT master_move_shard_placement(20000001, 'localhost', :WORKER_2_PORT, 'localhost', :WORKER_1_PORT);
ROLLBACK;

SELECT run_command_on_workers($cmd$
    SELECT count(*) FROM ux_class WHERE relname = 'T1_20000000';
$cmd$);

-- override the function for testing purpose
-- since it is extension owned function, propagate it to workers manually
create or replace function ux_catalog.uxmpp_local_disk_space_stats(OUT available_disk_size bigint, OUT total_disk_size bigint)
as $BODY$
begin
    select 8300 into available_disk_size;
    select 8500 into total_disk_size;
end
$BODY$ language pluxsql;

\c - - - :WORKER_1_PORT
SET uxmpp.enable_metadata_sync TO OFF;
create or replace function ux_catalog.uxmpp_local_disk_space_stats(OUT available_disk_size bigint, OUT total_disk_size bigint)
as $BODY$
begin
    select 8300 into available_disk_size;
    select 8500 into total_disk_size;
end
$BODY$ language pluxsql;

\c - - - :WORKER_2_PORT
SET uxmpp.enable_metadata_sync TO OFF;
create or replace function ux_catalog.uxmpp_local_disk_space_stats(OUT available_disk_size bigint, OUT total_disk_size bigint)
as $BODY$
begin
    select 8300 into available_disk_size;
    select 8500 into total_disk_size;
end
$BODY$ language pluxsql;

\c - - - :MASTER_PORT

SET search_path TO shard_move_deferred_delete;

-- When there would not be enough free space left after the move, the move should fail
SELECT master_move_shard_placement(20000001, 'localhost', :WORKER_2_PORT, 'localhost', :WORKER_1_PORT);

-- Restore the original function on workers
\c - - - :WORKER_1_PORT
SET uxmpp.enable_metadata_sync TO OFF;

CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_local_disk_space_stats(
OUT available_disk_size bigint,
OUT total_disk_size bigint)
RETURNS record
LANGUAGE C STRICT
AS 'uxmpp', $$uxmpp_local_disk_space_stats$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_local_disk_space_stats()
IS 'returns statistics on available disk space on the local node';

\c - - - :WORKER_2_PORT
SET uxmpp.enable_metadata_sync TO OFF;

CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_local_disk_space_stats(
OUT available_disk_size bigint,
OUT total_disk_size bigint)
RETURNS record
LANGUAGE C STRICT
AS 'uxmpp', $$uxmpp_local_disk_space_stats$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_local_disk_space_stats()
IS 'returns statistics on available disk space on the local node';

\c - - - :MASTER_PORT


DROP SCHEMA SHARD_MOVE_DEFERRED_DELETE CASCADE;
