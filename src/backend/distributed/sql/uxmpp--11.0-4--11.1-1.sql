#include "udfs/uxmpp_locks/11.1-1.sql"
#include "udfs/uxmpp_tables/11.1-1.sql"
#include "udfs/uxmpp_shards/11.1-1.sql"
#include "udfs/create_distributed_table_concurrently/11.1-1.sql"
#include "udfs/uxmpp_internal_delete_partition_metadata/11.1-1.sql"
#include "udfs/uxmpp_copy_shard_placement/11.1-1.sql"

-- We should not introduce breaking sql changes to upgrade files after they are released.
-- We did that for worker_fetch_foreign_file in v9.0.0 and worker_repartition_cleanup in v9.2.0.
-- When we try to drop those udfs in that file, they were missing for some clients unexpectedly
-- due to buggy changes in old upgrade scripts. For that case, the fix is to change DROP statements
-- with DROP IF EXISTS for those 2 udfs in 11.0-4--11.1-1.
-- Fixes an upgrade problem for worker_fetch_foreign_file when upgrade starts from 8.3 up to 11.1
-- Fixes an upgrade problem for worker_repartition_cleanup when upgrade starts from 9.1 up to 11.1
-- Refer the related PR https://github.com/uxmppdata/uxmpp/pull/6441 for more information
DROP FUNCTION IF EXISTS ux_catalog.worker_fetch_foreign_file(text, text, bigint, text[], integer[]);
DROP FUNCTION IF EXISTS ux_catalog.worker_repartition_cleanup(bigint);

DROP FUNCTION ux_catalog.worker_create_schema(bigint,text);
DROP FUNCTION ux_catalog.worker_cleanup_job_schema_cache();
DROP FUNCTION ux_catalog.worker_fetch_partition_file(bigint, integer, integer, integer, text, integer);
DROP FUNCTION ux_catalog.worker_hash_partition_table(bigint, integer, text, text, oid, anyarray);
DROP FUNCTION ux_catalog.worker_merge_files_into_table(bigint, integer, text[], text[]);
DROP FUNCTION ux_catalog.worker_range_partition_table(bigint, integer, text, text, oid, anyarray);

DO LANGUAGE PLUXSQL $check_columnar$
BEGIN
IF NOT EXISTS (SELECT 1 FROM ux_catalog.ux_extension AS e
             INNER JOIN ux_catalog.ux_depend AS d ON (d.refobjid = e.oid)
             INNER JOIN ux_catalog.ux_proc AS p ON (p.oid = d.objid)
             WHERE e.extname='uxmpp_columnar' and p.proname = 'columnar_handler'
  ) THEN
    #include "../../columnar/sql/columnar--11.0-3--11.1-1.sql"
END IF;
END;
$check_columnar$;

-- If uuxrading uxmpp, the columnar objects are already being a part of the
-- uxmpp extension, and must be detached so that they can be attached
-- to the uxmpp_columnar extension.
DO LANGUAGE PLUXSQL $check_uxmpp$
BEGIN
  IF EXISTS (SELECT 1 FROM ux_catalog.ux_extension AS e
             INNER JOIN ux_catalog.ux_depend AS d ON (d.refobjid = e.oid)
             INNER JOIN ux_catalog.ux_proc AS p ON (p.oid = d.objid)
             WHERE e.extname='uxmpp' and p.proname = 'columnar_handler'
  ) THEN
    ALTER EXTENSION uxmpp DROP SCHEMA columnar;
    ALTER EXTENSION uxmpp DROP SCHEMA columnar_internal;
    ALTER EXTENSION uxmpp DROP SEQUENCE columnar_internal.storageid_seq;

    -- columnar tables
    ALTER EXTENSION uxmpp DROP TABLE columnar_internal.options;
    ALTER EXTENSION uxmpp DROP TABLE columnar_internal.stripe;
    ALTER EXTENSION uxmpp DROP TABLE columnar_internal.chunk_group;
    ALTER EXTENSION uxmpp DROP TABLE columnar_internal.chunk;

    ALTER EXTENSION uxmpp DROP FUNCTION columnar_internal.columnar_handler;
    ALTER EXTENSION uxmpp DROP ACCESS METHOD columnar;
    ALTER EXTENSION uxmpp DROP FUNCTION ux_catalog.alter_columnar_table_set;
    ALTER EXTENSION uxmpp DROP FUNCTION ux_catalog.alter_columnar_table_reset;
    ALTER EXTENSION uxmpp DROP FUNCTION columnar.get_storage_id;

    -- columnar view
    ALTER EXTENSION uxmpp DROP VIEW columnar.storage;
    ALTER EXTENSION uxmpp DROP VIEW columnar.options;
    ALTER EXTENSION uxmpp DROP VIEW columnar.stripe;
    ALTER EXTENSION uxmpp DROP VIEW columnar.chunk_group;
    ALTER EXTENSION uxmpp DROP VIEW columnar.chunk;

    -- functions under uxmpp_internal for columnar
    ALTER EXTENSION uxmpp DROP FUNCTION uxmpp_internal.upgrade_columnar_storage;
    ALTER EXTENSION uxmpp DROP FUNCTION uxmpp_internal.downgrade_columnar_storage;
    ALTER EXTENSION uxmpp DROP FUNCTION uxmpp_internal.columnar_ensure_am_depends_catalog;

  END IF;
END $check_uxmpp$;
#include "udfs/uxmpp_prepare_ux_upgrade/11.1-1.sql"
#include "udfs/uxmpp_finish_ux_upgrade/11.1-1.sql"

DROP FUNCTION ux_catalog.get_all_active_transactions(OUT datid oid, OUT process_id int, OUT initiator_node_identifier int4,
                                                     OUT worker_query BOOL, OUT transaction_number int8, OUT transaction_stamp timestamptz,
                                                     OUT global_pid int8);
#include "udfs/get_all_active_transactions/11.1-1.sql"
#include "udfs/uxmpp_split_shard_by_split_points/11.1-1.sql"
#include "udfs/worker_split_copy/11.1-1.sql"
#include "udfs/worker_copy_table_to_node/11.1-1.sql"
#include "udfs/worker_split_shard_replication_setup/11.1-1.sql"
#include "udfs/uxmpp_isolation_test_session_is_blocked/11.1-1.sql"
#include "udfs/replicate_reference_tables/11.1-1.sql"
#include "udfs/worker_split_shard_release_dsm/11.1-1.sql"

DROP FUNCTION ux_catalog.isolate_tenant_to_new_shard(table_name regclass, tenant_id "any", cascade_option text);
#include "udfs/isolate_tenant_to_new_shard/11.1-1.sql"

-- Table of records to:
-- 1) Cleanup leftover resources after a failure
-- 2) Deferred drop of old shard placements after a split.
#include "udfs/uxmpp_cleanup_orphaned_resources/11.1-1.sql"

CREATE TABLE uxmpp.ux_dist_cleanup (
    record_id bigint primary key,
    operation_id bigint not null,
    object_type int not null,
    object_name text not null,
    node_group_id int not null,
    policy_type int not null
);
ALTER TABLE uxmpp.ux_dist_cleanup SET SCHEMA ux_catalog;
GRANT SELECT ON ux_catalog.ux_dist_cleanup TO public;

-- Sequence used to generate operation Ids and record Ids in ux_dist_cleanup_record.
CREATE SEQUENCE uxmpp.ux_dist_operationid_seq;
ALTER SEQUENCE uxmpp.ux_dist_operationid_seq SET SCHEMA ux_catalog;
GRANT SELECT ON ux_catalog.ux_dist_operationid_seq TO public;

CREATE SEQUENCE uxmpp.ux_dist_cleanup_recordid_seq;
ALTER SEQUENCE uxmpp.ux_dist_cleanup_recordid_seq SET SCHEMA ux_catalog;
GRANT SELECT ON ux_catalog.ux_dist_cleanup_recordid_seq TO public;

-- We recreate these two UDF from 11.0-1 on purpose, because we changed their
-- old definition. By recreating it here upgrades also pick up the new changes.
#include "udfs/ux_cancel_backend/11.0-1.sql"
#include "udfs/ux_terminate_backend/11.0-1.sql"

CREATE TYPE uxmpp.uxmpp_job_status AS ENUM ('scheduled', 'running', 'finished', 'cancelling', 'cancelled', 'failing', 'failed');
ALTER TYPE uxmpp.uxmpp_job_status SET SCHEMA ux_catalog;

CREATE TABLE uxmpp.ux_dist_background_job (
    job_id bigserial NOT NULL,
    state ux_catalog.uxmpp_job_status DEFAULT 'scheduled' NOT NULL,
    job_type name NOT NULL,
    description text NOT NULL,
    started_at timestamptz,
    finished_at timestamptz,

    CONSTRAINT ux_dist_background_job_pkey PRIMARY KEY (job_id)
);
ALTER TABLE uxmpp.ux_dist_background_job SET SCHEMA ux_catalog;
GRANT SELECT ON ux_catalog.ux_dist_background_job TO PUBLIC;
GRANT SELECT ON ux_catalog.ux_dist_background_job_job_id_seq TO PUBLIC;

CREATE TYPE uxmpp.uxmpp_task_status AS ENUM ('blocked', 'runnable', 'running', 'done', 'cancelling', 'error', 'unscheduled', 'cancelled');
ALTER TYPE uxmpp.uxmpp_task_status SET SCHEMA ux_catalog;

CREATE TABLE uxmpp.ux_dist_background_task(
    job_id bigint NOT NULL REFERENCES ux_catalog.ux_dist_background_job(job_id),
    task_id bigserial NOT NULL,
    owner regrole NOT NULL DEFAULT CURRENT_USER::regrole,
    pid integer,
    status ux_catalog.uxmpp_task_status default 'runnable' NOT NULL,
    command text NOT NULL,
    retry_count integer,
    not_before timestamptz, -- can be null to indicate no delay for start of the task, will be set on failure to delay retries
    message text NOT NULL DEFAULT '',

    CONSTRAINT ux_dist_background_task_pkey PRIMARY KEY (task_id),
    CONSTRAINT ux_dist_background_task_job_id_task_id UNIQUE (job_id, task_id) -- required for FK's to enforce tasks only reference other tasks within the same job
);
ALTER TABLE uxmpp.ux_dist_background_task SET SCHEMA ux_catalog;
CREATE INDEX ux_dist_background_task_status_task_id_index ON ux_catalog.ux_dist_background_task USING btree(status, task_id);
GRANT SELECT ON ux_catalog.ux_dist_background_task TO PUBLIC;
GRANT SELECT ON ux_catalog.ux_dist_background_task_task_id_seq TO PUBLIC;

CREATE TABLE uxmpp.ux_dist_background_task_depend(
   job_id bigint NOT NULL REFERENCES ux_catalog.ux_dist_background_job(job_id) ON DELETE CASCADE,
   task_id bigint NOT NULL,
   depends_on bigint NOT NULL,

   PRIMARY KEY (job_id, task_id, depends_on),
   FOREIGN KEY (job_id, task_id) REFERENCES ux_catalog.ux_dist_background_task (job_id, task_id) ON DELETE CASCADE,
   FOREIGN KEY (job_id, depends_on) REFERENCES ux_catalog.ux_dist_background_task (job_id, task_id) ON DELETE CASCADE
);

ALTER TABLE uxmpp.ux_dist_background_task_depend SET SCHEMA ux_catalog;
CREATE INDEX ux_dist_background_task_depend_task_id ON ux_catalog.ux_dist_background_task_depend USING btree(job_id, task_id);
CREATE INDEX ux_dist_background_task_depend_depends_on ON ux_catalog.ux_dist_background_task_depend USING btree(job_id, depends_on);
GRANT SELECT ON ux_catalog.ux_dist_background_task_depend TO PUBLIC;

#include "udfs/uxmpp_job_wait/11.1-1.sql"
#include "udfs/uxmpp_job_cancel/11.1-1.sql"
#include "udfs/uxmpp_rebalance_start/11.1-1.sql"
#include "udfs/uxmpp_rebalance_stop/11.1-1.sql"
#include "udfs/uxmpp_rebalance_wait/11.1-1.sql"
#include "udfs/get_rebalance_progress/11.1-1.sql"
