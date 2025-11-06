-- uxmpp--11.0-1--10.2-4
REVOKE SELECT ON ux_catalog.ux_dist_object FROM public;
ALTER TABLE ux_catalog.ux_dist_object SET SCHEMA uxmpp;

DROP FUNCTION ux_catalog.create_distributed_function(regprocedure, text, text, bool);

DROP FUNCTION ux_catalog.worker_partition_query_result(text, text, int, uxmpp.distribution_type, text[], text[], boolean, boolean, boolean);
#include "../udfs/worker_partition_query_result/9.2-1.sql"

CREATE FUNCTION ux_catalog.master_apply_delete_command(text)
    RETURNS integer
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME', $$master_apply_delete_command$$;
COMMENT ON FUNCTION ux_catalog.master_apply_delete_command(text)
    IS 'drop shards matching delete criteria and update metadata';

CREATE FUNCTION ux_catalog.master_get_table_metadata(
                                          relation_name text,
                                          OUT logical_relid oid,
                                          OUT part_storage_type "char",
                                          OUT part_method "char", OUT part_key text,
                                          OUT part_replica_count integer,
                                          OUT part_max_size bigint,
                                          OUT part_placement_policy integer)
    RETURNS record
    LANGUAGE C STABLE STRICT
    AS 'MODULE_PATHNAME', $$master_get_table_metadata$$;
COMMENT ON FUNCTION master_get_table_metadata(relation_name text)
    IS 'fetch metadata values for the table';

ALTER TABLE ux_catalog.ux_dist_partition DROP COLUMN autoconverted;

CREATE FUNCTION master_append_table_to_shard(bigint, text, text, integer)
    RETURNS real
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME', $$master_append_table_to_shard$$;
COMMENT ON FUNCTION master_append_table_to_shard(bigint, text, text, integer)
    IS 'append given table to all shard placements and update metadata';

GRANT ALL ON FUNCTION start_metadata_sync_to_node(text, integer) TO PUBLIC;
GRANT ALL ON FUNCTION stop_metadata_sync_to_node(text, integer,bool) TO PUBLIC;

DROP FUNCTION ux_catalog.uxmpp_disable_node(nodename text, nodeport integer, force bool);
CREATE FUNCTION ux_catalog.uxmpp_disable_node(nodename text, nodeport integer)
        RETURNS void
        LANGUAGE C STRICT
        AS 'MODULE_PATHNAME', $$uxmpp_disable_node$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_disable_node(nodename text, nodeport integer)
        IS 'removes node from the cluster temporarily';

DROP FUNCTION ux_catalog.uxmpp_check_connection_to_node (text, integer);
DROP FUNCTION ux_catalog.uxmpp_check_cluster_node_health ();

DROP FUNCTION ux_catalog.uxmpp_internal_add_object_metadata(text, text[], text[], integer, integer, boolean);
DROP FUNCTION ux_catalog.uxmpp_internal_add_colocation_metadata(int, int, int, regtype, oid);
DROP FUNCTION ux_catalog.uxmpp_internal_delete_colocation_metadata(int);
DROP FUNCTION ux_catalog.uxmpp_run_local_command(text);
DROP FUNCTION ux_catalog.worker_drop_sequence_dependency(text);
DROP FUNCTION ux_catalog.worker_drop_shell_table(table_name text);

CREATE OR REPLACE VIEW ux_catalog.uxmpp_shards_on_worker AS
	SELECT n.nspname as "Schema",
	  c.relname as "Name",
	  CASE c.relkind WHEN 'r' THEN 'table' WHEN 'v' THEN 'view' WHEN 'm' THEN 'materialized view' WHEN 'i' THEN 'index' WHEN 'S' THEN 'sequence' WHEN 's' THEN 'special' WHEN 'f' THEN 'foreign table' WHEN 'p' THEN 'table' END as "Type",
	  ux_catalog.ux_get_userbyid(c.relowner) as "Owner"
	FROM ux_catalog.ux_class c
	     LEFT JOIN ux_catalog.ux_namespace n ON n.oid = c.relnamespace
	WHERE c.relkind IN ('r','p','v','m','S','f','')
	      AND n.nspname <> 'ux_catalog'
	      AND n.nspname <> 'information_schema'
	      AND n.nspname !~ '^ux_toast'
          AND ux_catalog.relation_is_a_known_shard(c.oid)
	ORDER BY 1,2;

CREATE OR REPLACE VIEW ux_catalog.uxmpp_shard_indexes_on_worker AS
SELECT n.nspname as "Schema",
  c.relname as "Name",
  CASE c.relkind WHEN 'r' THEN 'table' WHEN 'v' THEN 'view' WHEN 'm' THEN 'materialized view' WHEN 'i' THEN 'index' WHEN 'S' THEN 'sequence' WHEN 's' THEN 'special' WHEN 'f' THEN 'foreign table' WHEN 'p' THEN 'table' END as "Type",
  ux_catalog.ux_get_userbyid(c.relowner) as "Owner",
 c2.relname as "Table"
FROM ux_catalog.ux_class c
     LEFT JOIN ux_catalog.ux_namespace n ON n.oid = c.relnamespace
     LEFT JOIN ux_catalog.ux_index i ON i.indexrelid = c.oid
     LEFT JOIN ux_catalog.ux_class c2 ON i.indrelid = c2.oid
WHERE c.relkind IN ('i','')
      AND n.nspname <> 'ux_catalog'
      AND n.nspname <> 'information_schema'
      AND n.nspname !~ '^ux_toast'
      AND ux_catalog.relation_is_a_known_shard(c.oid)
ORDER BY 1,2;

DROP FUNCTION ux_catalog.uxmpp_shards_on_worker();
DROP FUNCTION ux_catalog.uxmpp_shard_indexes_on_worker();
#include "../udfs/create_distributed_function/9.0-1.sql"
ALTER TABLE uxmpp.ux_dist_object DROP COLUMN force_delegation;

SET search_path = 'ux_catalog';


DROP FUNCTION IF EXISTS get_all_active_transactions();


CREATE OR REPLACE FUNCTION get_all_active_transactions(OUT datid oid, OUT process_id int, OUT initiator_node_identifier int4, OUT worker_query BOOL,
                                                       OUT transaction_number int8, OUT transaction_stamp timestamptz)
RETURNS SETOF RECORD
LANGUAGE C STRICT AS 'MODULE_PATHNAME',
$$get_all_active_transactions$$;

COMMENT ON FUNCTION get_all_active_transactions(OUT datid oid, OUT datname text, OUT process_id int, OUT initiator_node_identifier int4, OUT worker_query BOOL,
                                                OUT transaction_number int8, OUT transaction_stamp timestamptz)
IS 'returns distributed transaction ids of active distributed transactions';

DROP FUNCTION IF EXISTS get_global_active_transactions();

CREATE FUNCTION get_global_active_transactions(OUT datid oid, OUT process_id int, OUT initiator_node_identifier int4, OUT worker_query BOOL, OUT transaction_number int8, OUT transaction_stamp timestamptz)
  RETURNS SETOF RECORD
  LANGUAGE C STRICT
  AS 'MODULE_PATHNAME', $$get_global_active_transactions$$;
 COMMENT ON FUNCTION get_global_active_transactions(OUT database_id oid, OUT process_id int, OUT initiator_node_identifier int4, OUT transaction_number int8, OUT transaction_stamp timestamptz)
     IS 'returns distributed transaction ids of active distributed transactions from each node of the cluster';

RESET search_path;

DROP VIEW ux_catalog.uxmpp_lock_waits;

DROP FUNCTION uxmpp_internal_local_blocked_processes;
DROP FUNCTION uxmpp_internal_global_blocked_processes;

DROP VIEW IF EXISTS ux_catalog.uxmpp_dist_stat_activity;
DROP FUNCTION IF EXISTS ux_catalog.uxmpp_dist_stat_activity;

CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_dist_stat_activity(OUT query_hostname text, OUT query_hostport int, OUT distributed_query_host_name text, OUT distributed_query_host_port int,
                                                    OUT transaction_number int8, OUT transaction_stamp timestamptz, OUT datid oid, OUT datname name,
                                                    OUT pid int, OUT usesysid oid, OUT usename name, OUT application_name text, OUT client_addr INET,
                                                    OUT client_hostname TEXT, OUT client_port int, OUT backend_start timestamptz, OUT xact_start timestamptz,
                                                    OUT query_start timestamptz, OUT state_change timestamptz, OUT wait_event_type text, OUT wait_event text,
                                                    OUT state text, OUT backend_xid xid, OUT backend_xmin xid, OUT query text, OUT backend_type text)
RETURNS SETOF RECORD
LANGUAGE C STRICT AS 'MODULE_PATHNAME',
$$uxmpp_dist_stat_activity$$;

COMMENT ON FUNCTION ux_catalog.uxmpp_dist_stat_activity(OUT query_hostname text, OUT query_hostport int, OUT distributed_query_host_name text, OUT distributed_query_host_port int,
                                             OUT transaction_number int8, OUT transaction_stamp timestamptz, OUT datid oid, OUT datname name,
                                             OUT pid int, OUT usesysid oid, OUT usename name, OUT application_name text, OUT client_addr INET,
                                             OUT client_hostname TEXT, OUT client_port int, OUT backend_start timestamptz, OUT xact_start timestamptz,
                                             OUT query_start timestamptz, OUT state_change timestamptz, OUT wait_event_type text, OUT wait_event text,
                                             OUT state text, OUT backend_xid xid, OUT backend_xmin xid, OUT query text, OUT backend_type text)
IS 'returns distributed transaction activity on distributed tables';

CREATE VIEW uxmpp.uxmpp_dist_stat_activity AS
SELECT * FROM ux_catalog.uxmpp_dist_stat_activity();
ALTER VIEW uxmpp.uxmpp_dist_stat_activity SET SCHEMA ux_catalog;
GRANT SELECT ON ux_catalog.uxmpp_dist_stat_activity TO PUBLIC;

SET search_path = 'ux_catalog';
DROP VIEW IF EXISTS uxmpp_worker_stat_activity;
DROP FUNCTION IF EXISTS uxmpp_worker_stat_activity;

CREATE OR REPLACE FUNCTION uxmpp_worker_stat_activity(OUT query_hostname text, OUT query_hostport int, OUT distributed_query_host_name text, OUT distributed_query_host_port int,
                                                      OUT transaction_number int8, OUT transaction_stamp timestamptz, OUT datid oid, OUT datname name,
                                                      OUT pid int, OUT usesysid oid, OUT usename name, OUT application_name text, OUT client_addr INET,
                                                      OUT client_hostname TEXT, OUT client_port int, OUT backend_start timestamptz, OUT xact_start timestamptz,
                                                      OUT query_start timestamptz, OUT state_change timestamptz, OUT wait_event_type text, OUT wait_event text,
                                                      OUT state text, OUT backend_xid xid, OUT backend_xmin xid, OUT query text, OUT backend_type text)
RETURNS SETOF RECORD
LANGUAGE C STRICT AS 'MODULE_PATHNAME',
$$uxmpp_worker_stat_activity$$;

COMMENT ON FUNCTION uxmpp_worker_stat_activity(OUT query_hostname text, OUT query_hostport int, OUT distributed_query_host_name text, OUT distributed_query_host_port int,
                                               OUT transaction_number int8, OUT transaction_stamp timestamptz, OUT datid oid, OUT datname name,
                                               OUT pid int, OUT usesysid oid, OUT usename name, OUT application_name text, OUT client_addr INET,
                                               OUT client_hostname TEXT, OUT client_port int, OUT backend_start timestamptz, OUT xact_start timestamptz,
                                               OUT query_start timestamptz, OUT state_change timestamptz, OUT wait_event_type text, OUT wait_event text,
                                               OUT state text, OUT backend_xid xid, OUT backend_xmin xid, OUT query text, OUT backend_type text)
IS 'returns distributed transaction activity on shards of distributed tables';

DROP FUNCTION ux_catalog.worker_create_or_replace_object(text[]);
#include "../udfs/worker_create_or_replace_object/9.0-1.sql"

DROP FUNCTION IF EXISTS ux_catalog.ux_cancel_backend(bigint);
DROP FUNCTION IF EXISTS ux_catalog.ux_terminate_backend(bigint, bigint);

DROP FUNCTION ux_catalog.dump_local_wait_edges;
CREATE FUNCTION ux_catalog.dump_local_wait_edges(
                    OUT waiting_pid int4,
                    OUT waiting_node_id int4,
                    OUT waiting_transaction_num int8,
                    OUT waiting_transaction_stamp timestamptz,
                    OUT blocking_pid int4,
                    OUT blocking_node_id int4,
                    OUT blocking_transaction_num int8,
                    OUT blocking_transaction_stamp timestamptz,
                    OUT blocking_transaction_waiting bool)
RETURNS SETOF RECORD
LANGUAGE C STRICT
AS $$MODULE_PATHNAME$$, $$dump_local_wait_edges$$;
COMMENT ON FUNCTION ux_catalog.dump_local_wait_edges()
IS 'returns all local lock wait chains, that start from distributed transactions';

DROP FUNCTION ux_catalog.dump_global_wait_edges;
CREATE FUNCTION ux_catalog.dump_global_wait_edges(
                    OUT waiting_pid int4,
                    OUT waiting_node_id int4,
                    OUT waiting_transaction_num int8,
                    OUT waiting_transaction_stamp timestamptz,
                    OUT blocking_pid int4,
                    OUT blocking_node_id int4,
                    OUT blocking_transaction_num int8,
                    OUT blocking_transaction_stamp timestamptz,
                    OUT blocking_transaction_waiting bool)
RETURNS SETOF RECORD
LANGUAGE 'c' STRICT
AS $$MODULE_PATHNAME$$, $$dump_global_wait_edges$$;
COMMENT ON FUNCTION ux_catalog.dump_global_wait_edges()
IS 'returns a global list of blocked transactions originating from this node';

DROP FUNCTION ux_catalog.uxmpp_isolation_test_session_is_blocked(pBlockedPid integer, pInterestingPids integer[]);
CREATE FUNCTION ux_catalog.uxmpp_isolation_test_session_is_blocked(pBlockedPid integer, pInterestingPids integer[])
RETURNS boolean AS $$
  DECLARE
    mBlockedTransactionNum int8;
    workerProcessId integer := current_setting('uxmpp.isolation_test_session_remote_process_id');
    coordinatorProcessId integer := current_setting('uxmpp.isolation_test_session_process_id');
  BEGIN
    IF ux_catalog.old_ux_isolation_test_session_is_blocked(pBlockedPid, pInterestingPids) THEN
      RETURN true;
    END IF;

    -- ux says we're not blocked locally; check whether we're blocked globally.
    -- Note that worker process may be blocked or waiting for a lock. So we need to
    -- get transaction number for both of them. Following IF provides the transaction
    -- number when the worker process waiting for other session.
    IF EXISTS (SELECT transaction_number FROM get_global_active_transactions()
               WHERE process_id = workerProcessId AND pBlockedPid = coordinatorProcessId) THEN
      SELECT transaction_number INTO mBlockedTransactionNum FROM get_global_active_transactions()
      WHERE process_id = workerProcessId AND pBlockedPid = coordinatorProcessId;
    ELSE
      -- Check whether transactions initiated from the coordinator get locked
      SELECT transaction_number INTO mBlockedTransactionNum
        FROM get_all_active_transactions() WHERE process_id = pBlockedPid;
    END IF;

    RETURN EXISTS (
      SELECT 1 FROM dump_global_wait_edges()
        WHERE waiting_transaction_num = mBlockedTransactionNum
    ) OR EXISTS (
      -- Check on the workers if any logical replication job spawned by the
      -- current PID is blocked, by checking it's application name
      -- Query is heavily based on: https://wiki.uxsino.com/wiki/Lock_Monitoring
      SELECT result FROM run_command_on_workers($two$
        SELECT blocked_activity.application_name AS blocked_application
           FROM  ux_catalog.ux_locks         blocked_locks
            JOIN ux_catalog.ux_stat_activity blocked_activity  ON blocked_activity.pid = blocked_locks.pid
            JOIN ux_catalog.ux_locks         blocking_locks
                ON blocking_locks.locktype = blocked_locks.locktype
                AND blocking_locks.DATABASE IS NOT DISTINCT FROM blocked_locks.DATABASE
                AND blocking_locks.relation IS NOT DISTINCT FROM blocked_locks.relation
                AND blocking_locks.page IS NOT DISTINCT FROM blocked_locks.page
                AND blocking_locks.tuple IS NOT DISTINCT FROM blocked_locks.tuple
                AND blocking_locks.virtualxid IS NOT DISTINCT FROM blocked_locks.virtualxid
                AND blocking_locks.transactionid IS NOT DISTINCT FROM blocked_locks.transactionid
                AND blocking_locks.classid IS NOT DISTINCT FROM blocked_locks.classid
                AND blocking_locks.objid IS NOT DISTINCT FROM blocked_locks.objid
                AND blocking_locks.objsubid IS NOT DISTINCT FROM blocked_locks.objsubid
                AND blocking_locks.pid != blocked_locks.pid
            JOIN ux_catalog.ux_stat_activity blocking_activity ON blocking_activity.pid = blocking_locks.pid
           WHERE NOT blocked_locks.GRANTED AND blocked_activity.application_name LIKE 'uxmpp_shard_move_subscription_%'
        $two$) where result=ux_catalog.concat('uxmpp_shard_move_subscription_', pBlockedPid));

  END;
$$ LANGUAGE pluxsql;

REVOKE ALL ON FUNCTION uxmpp_isolation_test_session_is_blocked(integer,integer[]) FROM PUBLIC;

DROP FUNCTION ux_catalog.uxmpp_blocking_pids(pBlockedPid integer);
CREATE FUNCTION ux_catalog.uxmpp_blocking_pids(pBlockedPid integer)
RETURNS int4[] AS $$
  DECLARE
    mLocalBlockingPids int4[];
    mRemoteBlockingPids int4[];
    mLocalTransactionNum int8;
  BEGIN
    SELECT ux_catalog.old_ux_blocking_pids(pBlockedPid) INTO mLocalBlockingPids;

    IF (array_length(mLocalBlockingPids, 1) > 0) THEN
      RETURN mLocalBlockingPids;
    END IF;

    -- ux says we're not blocked locally; check whether we're blocked globally.
    SELECT transaction_number INTO mLocalTransactionNum
      FROM get_all_active_transactions() WHERE process_id = pBlockedPid;

    SELECT array_agg(process_id) INTO mRemoteBlockingPids FROM (
      WITH activeTransactions AS (
        SELECT process_id, transaction_number FROM get_all_active_transactions()
      ), blockingTransactions AS (
        SELECT blocking_transaction_num AS txn_num FROM dump_global_wait_edges()
        WHERE waiting_transaction_num = mLocalTransactionNum
      )
      SELECT activeTransactions.process_id FROM activeTransactions, blockingTransactions
      WHERE activeTransactions.transaction_number = blockingTransactions.txn_num
    ) AS sub;

    RETURN mRemoteBlockingPids;
  END;
$$ LANGUAGE pluxsql;
REVOKE ALL ON FUNCTION uxmpp_blocking_pids(integer) FROM PUBLIC;

CREATE VIEW uxmpp.uxmpp_worker_stat_activity AS
SELECT * FROM ux_catalog.uxmpp_worker_stat_activity();
ALTER VIEW uxmpp.uxmpp_worker_stat_activity SET SCHEMA ux_catalog;
GRANT SELECT ON ux_catalog.uxmpp_worker_stat_activity TO PUBLIC;

-- we have to recreate this view because we drop uxmpp_dist_stat_activity that this view depends
CREATE VIEW uxmpp.uxmpp_lock_waits AS

WITH
uxmpp_dist_stat_activity AS
(
  SELECT * FROM uxmpp_dist_stat_activity
),
unique_global_wait_edges AS
(
  SELECT DISTINCT ON(waiting_node_id, waiting_transaction_num, blocking_node_id, blocking_transaction_num) * FROM dump_global_wait_edges()
),
uxmpp_dist_stat_activity_with_node_id AS
(
  SELECT
  uxmpp_dist_stat_activity.*, (CASE uxmpp_dist_stat_activity.distributed_query_host_name WHEN 'coordinator_host' THEN 0 ELSE ux_dist_node.nodeid END) as initiator_node_id
  FROM
  uxmpp_dist_stat_activity LEFT JOIN ux_dist_node
  ON
  uxmpp_dist_stat_activity.distributed_query_host_name = ux_dist_node.nodename AND
  uxmpp_dist_stat_activity.distributed_query_host_port = ux_dist_node.nodeport
)
SELECT
 waiting.pid AS waiting_pid,
 blocking.pid AS blocking_pid,
 waiting.query AS blocked_statement,
 blocking.query AS current_statement_in_blocking_process,
 waiting.initiator_node_id AS waiting_node_id,
 blocking.initiator_node_id AS blocking_node_id,
 waiting.distributed_query_host_name AS waiting_node_name,
 blocking.distributed_query_host_name AS blocking_node_name,
 waiting.distributed_query_host_port AS waiting_node_port,
 blocking.distributed_query_host_port AS blocking_node_port
FROM
 unique_global_wait_edges
JOIN
 uxmpp_dist_stat_activity_with_node_id waiting ON (unique_global_wait_edges.waiting_transaction_num = waiting.transaction_number AND unique_global_wait_edges.waiting_node_id = waiting.initiator_node_id)
JOIN
 uxmpp_dist_stat_activity_with_node_id blocking ON (unique_global_wait_edges.blocking_transaction_num = blocking.transaction_number AND unique_global_wait_edges.blocking_node_id = blocking.initiator_node_id);

ALTER VIEW uxmpp.uxmpp_lock_waits SET SCHEMA ux_catalog;
GRANT SELECT ON ux_catalog.uxmpp_lock_waits TO PUBLIC;

DROP FUNCTION ux_catalog.uxmpp_finalize_upgrade_to_uxmpp11(bool);
DROP FUNCTION ux_catalog.uxmpp_calculate_gpid(integer,integer);
DROP FUNCTION ux_catalog.uxmpp_backend_gpid();
DROP FUNCTION get_nodeid_for_groupid(integer);

RESET search_path;

DROP VIEW ux_catalog.uxmpp_stat_activity;
DROP FUNCTION ux_catalog.uxmpp_stat_activity;
DROP FUNCTION ux_catalog.run_command_on_all_nodes;

DROP FUNCTION ux_catalog.uxmpp_nodename_for_nodeid(integer);
DROP FUNCTION ux_catalog.uxmpp_nodeport_for_nodeid(integer);

DROP FUNCTION ux_catalog.uxmpp_nodeid_for_gpid(bigint);
DROP FUNCTION ux_catalog.uxmpp_pid_for_gpid(bigint);

DROP FUNCTION ux_catalog.uxmpp_coordinator_nodeid();
