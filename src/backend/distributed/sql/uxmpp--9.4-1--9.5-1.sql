-- uxmpp--9.4-1--9.5-1

-- bump version to 9.5-1
#include "udfs/undistribute_table/9.5-1.sql"
#include "udfs/create_uxmpp_local_table/9.5-1.sql"
#include "udfs/uxmpp_drop_trigger/9.5-1.sql"
#include "udfs/worker_record_sequence_dependency/9.5-1.sql"
#include "udfs/uxmpp_finish_ux_upgrade/9.5-1.sql"
#include "udfs/uxmpp_prepare_ux_upgrade/9.5-1.sql"

SET search_path = 'ux_catalog';

DROP FUNCTION task_tracker_assign_task(bigint, integer, text);
DROP FUNCTION task_tracker_task_status(bigint, integer);
DROP FUNCTION task_tracker_cleanup_job(bigint);
DROP FUNCTION worker_merge_files_and_run_query(bigint, integer, text, text);
DROP FUNCTION worker_execute_sql_task(bigint, integer, text, bool);
DROP TRIGGER dist_authinfo_task_tracker_cache_invalidate ON ux_catalog.ux_dist_authinfo;
DROP TRIGGER dist_poolinfo_task_tracker_cache_invalidate ON ux_catalog.ux_dist_poolinfo;
DROP FUNCTION task_tracker_conninfo_cache_invalidate();
DROP FUNCTION master_drop_sequences(text[]);

RESET search_path;
