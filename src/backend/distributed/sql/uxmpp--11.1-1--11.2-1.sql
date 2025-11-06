-- uxmpp--11.1-1--11.2-1

DROP FUNCTION ux_catalog.worker_append_table_to_shard(text, text, text, integer);

#include "udfs/get_rebalance_progress/11.2-1.sql"
#include "udfs/uxmpp_isolation_test_session_is_blocked/11.2-1.sql"
#include "datatypes/uxmpp_cluster_clock/11.2-1.sql"
#include "udfs/uxmpp_get_node_clock/11.2-1.sql"
#include "udfs/uxmpp_get_transaction_clock/11.2-1.sql"
#include "udfs/uxmpp_is_clock_after/11.2-1.sql"
#include "udfs/uxmpp_internal_adjust_local_clock_to_remote/11.2-1.sql"
#include "udfs/uxmpp_job_list/11.2-1.sql"
#include "udfs/uxmpp_job_status/11.2-1.sql"
#include "udfs/uxmpp_rebalance_status/11.2-1.sql"
#include "udfs/worker_split_shard_replication_setup/11.2-1.sql"
#include "udfs/uxmpp_task_wait/11.2-1.sql"
#include "udfs/uxmpp_prepare_ux_upgrade/11.2-1.sql"
#include "udfs/uxmpp_finish_ux_upgrade/11.2-1.sql"
#include "udfs/uxmpp_copy_shard_placement/11.2-1.sql"
#include "udfs/uxmpp_move_shard_placement/11.2-1.sql"
#include "udfs/uxmpp_internal_add_placement_metadata/11.2-1.sql";

-- drop orphaned shards after inserting records for them into ux_dist_cleanup
INSERT INTO ux_dist_cleanup
    SELECT nextval('ux_dist_cleanup_recordid_seq'), 0, 1, shard_name(sh.logicalrelid, sh.shardid) AS object_name, plc.groupid AS node_group_id, 0
        FROM ux_dist_placement plc
        JOIN ux_dist_shard sh ON sh.shardid = plc.shardid
        WHERE plc.shardstate = 4;

DELETE FROM ux_dist_placement WHERE shardstate = 4;
