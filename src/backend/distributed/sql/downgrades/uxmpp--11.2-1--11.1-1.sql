-- uxmpp--11.2-1--11.1-1
#include "../udfs/get_rebalance_progress/11.1-1.sql"
#include "../udfs/uxmpp_isolation_test_session_is_blocked/11.1-1.sql"
DROP FUNCTION ux_catalog.uxmpp_get_node_clock();
DROP FUNCTION ux_catalog.uxmpp_get_transaction_clock();
DROP FUNCTION ux_catalog.uxmpp_internal_adjust_local_clock_to_remote(cluster_clock);
DROP FUNCTION ux_catalog.uxmpp_is_clock_after(cluster_clock, cluster_clock);
DROP FUNCTION ux_catalog.uxmpp_job_list();
DROP FUNCTION ux_catalog.uxmpp_job_status(bigint,boolean);
DROP FUNCTION ux_catalog.uxmpp_rebalance_status(boolean);
DROP FUNCTION ux_catalog.cluster_clock_logical(cluster_clock);
DROP SEQUENCE ux_catalog.ux_dist_clock_logical_seq;
DROP OPERATOR CLASS ux_catalog.cluster_clock_ops USING btree CASCADE;
DROP OPERATOR FAMILY ux_catalog.cluster_clock_ops USING btree CASCADE;
DROP TYPE ux_catalog.cluster_clock CASCADE;
DROP FUNCTION ux_catalog.worker_split_shard_replication_setup(ux_catalog.split_shard_info[], bigint);
DROP TYPE ux_catalog.replication_slot_info;
DROP TYPE ux_catalog.split_shard_info;

CREATE FUNCTION ux_catalog.worker_append_table_to_shard(text, text, text, integer)
    RETURNS void
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME', $$worker_append_table_to_shard$$;
COMMENT ON FUNCTION ux_catalog.worker_append_table_to_shard(text, text, text, integer)
    IS 'append a regular table''s contents to the shard';

#include "../udfs/worker_split_shard_replication_setup/11.1-1.sql"
DROP FUNCTION ux_catalog.uxmpp_task_wait(bigint, ux_catalog.uxmpp_task_status);
#include "../udfs/uxmpp_prepare_ux_upgrade/11.1-1.sql"
#include "../udfs/uxmpp_finish_ux_upgrade/11.1-1.sql"

DROP FUNCTION ux_catalog.uxmpp_copy_shard_placement(bigint, integer, integer, uxmpp.shard_transfer_mode);
DROP FUNCTION ux_catalog.uxmpp_move_shard_placement(bigint, integer, integer, uxmpp.shard_transfer_mode);
DROP FUNCTION ux_catalog.uxmpp_internal_add_placement_metadata(bigint, bigint, integer, bigint);
#include "../udfs/uxmpp_internal_add_placement_metadata/10.2-1.sql"
