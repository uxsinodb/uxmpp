CREATE FUNCTION ux_catalog.worker_create_schema(jobid bigint, username text)
 RETURNS void
 LANGUAGE c
 STRICT
AS 'MODULE_PATHNAME', $function$worker_create_schema$function$;

CREATE FUNCTION ux_catalog.worker_cleanup_job_schema_cache()
 RETURNS void
 LANGUAGE c
 STRICT
AS 'MODULE_PATHNAME', $function$worker_cleanup_job_schema_cache$function$;

CREATE FUNCTION ux_catalog.worker_fetch_foreign_file(text, text, bigint, text[], integer[])
 RETURNS void
 LANGUAGE c
 STRICT
AS 'MODULE_PATHNAME', $function$worker_fetch_foreign_file$function$;

CREATE FUNCTION ux_catalog.worker_fetch_partition_file(bigint, integer, integer, integer, text, integer)
 RETURNS void
 LANGUAGE c
 STRICT
AS 'MODULE_PATHNAME', $function$worker_fetch_partition_file$function$;

CREATE FUNCTION ux_catalog.worker_hash_partition_table(bigint, integer, text, text, oid, anyarray)
 RETURNS void
 LANGUAGE c
 STRICT
AS 'MODULE_PATHNAME', $function$worker_hash_partition_table$function$;

CREATE FUNCTION ux_catalog.worker_merge_files_into_table(bigint, integer, text[], text[])
 RETURNS void
 LANGUAGE c
 STRICT
AS 'MODULE_PATHNAME', $function$worker_merge_files_into_table$function$;

CREATE FUNCTION ux_catalog.worker_range_partition_table(bigint, integer, text, text, oid, anyarray)
 RETURNS void
 LANGUAGE c
 STRICT
AS 'MODULE_PATHNAME', $function$worker_range_partition_table$function$;

CREATE FUNCTION ux_catalog.worker_repartition_cleanup(bigint)
 RETURNS void
 LANGUAGE c
 STRICT
AS 'MODULE_PATHNAME', $function$worker_repartition_cleanup$function$;

-- add relations to uxmpp
ALTER EXTENSION uxmpp ADD SCHEMA columnar;
ALTER EXTENSION uxmpp ADD SEQUENCE columnar.storageid_seq;
ALTER EXTENSION uxmpp ADD TABLE columnar.options;
ALTER EXTENSION uxmpp ADD TABLE columnar.stripe;
ALTER EXTENSION uxmpp ADD TABLE columnar.chunk_group;
ALTER EXTENSION uxmpp ADD TABLE columnar.chunk;

ALTER EXTENSION uxmpp ADD FUNCTION columnar.columnar_handler;
ALTER EXTENSION uxmpp ADD ACCESS METHOD columnar;
ALTER EXTENSION uxmpp ADD FUNCTION ux_catalog.alter_columnar_table_set;
ALTER EXTENSION uxmpp ADD FUNCTION ux_catalog.alter_columnar_table_reset;

ALTER EXTENSION uxmpp ADD FUNCTION uxmpp_internal.upgrade_columnar_storage;
ALTER EXTENSION uxmpp ADD FUNCTION uxmpp_internal.downgrade_columnar_storage;
ALTER EXTENSION uxmpp ADD FUNCTION uxmpp_internal.columnar_ensure_am_depends_catalog;

DROP FUNCTION ux_catalog.uxmpp_split_shard_by_split_points(
    shard_id bigint,
    split_points text[],
    node_ids integer[],
    shard_transfer_mode uxmpp.shard_transfer_mode);
DROP FUNCTION ux_catalog.worker_split_copy(
    source_shard_id bigint,
    distribution_column text,
    splitCopyInfos ux_catalog.split_copy_info[]);
DROP TYPE ux_catalog.split_copy_info;

DROP FUNCTION ux_catalog.worker_copy_table_to_node(
    source_table regclass,
    target_node_id integer);

DROP FUNCTION ux_catalog.worker_split_shard_replication_setup(
    splitShardInfo ux_catalog.split_shard_info[]);
DROP TYPE ux_catalog.split_shard_info;
DROP TYPE ux_catalog.replication_slot_info;

DROP FUNCTION ux_catalog.worker_split_shard_release_dsm();

DROP FUNCTION ux_catalog.get_all_active_transactions(OUT datid oid, OUT process_id int, OUT initiator_node_identifier int4,
                                                     OUT worker_query BOOL, OUT transaction_number int8, OUT transaction_stamp timestamptz,
                                                     OUT global_pid int8);
#include "../udfs/get_all_active_transactions/11.0-1.sql"

DROP VIEW ux_catalog.uxmpp_locks;
DROP FUNCTION ux_catalog.uxmpp_locks();

#include "../udfs/uxmpp_tables/10.0-4.sql"
#include "../udfs/uxmpp_shards/10.1-1.sql"

DROP FUNCTION ux_catalog.replicate_reference_tables(uxmpp.shard_transfer_mode);
#include "../udfs/replicate_reference_tables/9.3-2.sql"

DROP FUNCTION ux_catalog.isolate_tenant_to_new_shard(table_name regclass, tenant_id "any", cascade_option text, shard_transfer_mode uxmpp.shard_transfer_mode);
#include "../udfs/isolate_tenant_to_new_shard/8.0-1.sql"
DROP FUNCTION ux_catalog.create_distributed_table_concurrently;
DROP FUNCTION ux_catalog.uxmpp_internal_delete_partition_metadata(regclass);

-- Check if user has any cleanup records.
-- If not, DROP ux_dist_cleanup and continue safely.
-- Otherwise, raise an exception to stop the downgrade process.
DO $$
DECLARE
    cleanup_record_count INTEGER;
BEGIN
    SELECT COUNT(*) INTO cleanup_record_count FROM ux_dist_cleanup;

    IF cleanup_record_count = 0 THEN
        -- no cleanup records exist, can safely downgrade
        DROP TABLE ux_catalog.ux_dist_cleanup;
    ELSE
        RAISE EXCEPTION 'ux_dist_cleanup is introduced in UXmpp 11.1'
        USING HINT = 'To downgrade UXmpp to an older version, you should '
                     'first cleanup all the orphaned resources and make sure '
                     'ux_dist_cleanup is empty, by executing '
                     'CALL uxmpp_cleanup_orphaned_resources();';
    END IF;
END;
$$ LANGUAGE pluxsql;

DROP SEQUENCE ux_catalog.ux_dist_operationid_seq;
DROP SEQUENCE ux_catalog.ux_dist_cleanup_recordid_seq;
DROP PROCEDURE ux_catalog.uxmpp_cleanup_orphaned_resources();

DROP FUNCTION ux_catalog.uxmpp_rebalance_start(name, bool, uxmpp.shard_transfer_mode);
DROP FUNCTION ux_catalog.uxmpp_rebalance_stop();
DROP FUNCTION ux_catalog.uxmpp_rebalance_wait();
DROP FUNCTION ux_catalog.uxmpp_job_cancel(bigint);
DROP FUNCTION ux_catalog.uxmpp_job_wait(bigint, ux_catalog.uxmpp_job_status);
DROP TABLE ux_catalog.ux_dist_background_task_depend;
DROP TABLE ux_catalog.ux_dist_background_task;
DROP TYPE ux_catalog.uxmpp_task_status;
DROP TABLE ux_catalog.ux_dist_background_job;
DROP TYPE ux_catalog.uxmpp_job_status;
DROP FUNCTION ux_catalog.uxmpp_copy_shard_placement;
#include "../udfs/uxmpp_copy_shard_placement/10.0-1.sql"
#include "../udfs/get_rebalance_progress/10.1-1.sql"
