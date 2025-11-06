-- uxmpp--10.1-1--10.0-4

-- This migration file aims to fix the issues with upgrades on clusters without public schema.

-- copy of uxmpp--10.1-1--10.0-3

-- remove databases as distributed objects to prevent unknown object types being managed
-- on older versions.
DELETE FROM uxmpp.ux_dist_object
      WHERE classid = 'ux_catalog.ux_database'::regclass::oid;

#include "../../../columnar/sql/downgrades/columnar--10.1-1--10.0-3.sql"

DROP FUNCTION ux_catalog.create_distributed_table(regclass, text, uxmpp.distribution_type, text, int);
CREATE FUNCTION create_distributed_table(table_name regclass,
										 distribution_column text,
										 distribution_type uxmpp.distribution_type DEFAULT 'hash',
										 colocate_with text DEFAULT 'default')
    RETURNS void
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME', $$create_distributed_table$$;
COMMENT ON FUNCTION create_distributed_table(table_name regclass,
											 distribution_column text,
											 distribution_type uxmpp.distribution_type,
											 colocate_with text)
    IS 'creates a distributed table';

DROP FUNCTION ux_catalog.worker_partitioned_relation_total_size(regclass);
DROP FUNCTION ux_catalog.worker_partitioned_relation_size(regclass);
DROP FUNCTION ux_catalog.worker_partitioned_table_size(regclass);
DROP FUNCTION ux_catalog.uxmpp_local_disk_space_stats();

#include "../udfs/uxmpp_prepare_ux_upgrade/9.5-1.sql"
#include "../udfs/uxmpp_finish_ux_upgrade/10.0-1.sql"
#include "../udfs/get_rebalance_table_shards_plan/9.2-1.sql"

-- the migration for uxmpp_add_rebalance_strategy from 9.2-1 was the first one,
-- so it doesn't have a DROP. This is why we DROP manually here.
DROP FUNCTION ux_catalog.uxmpp_add_rebalance_strategy;
#include "../udfs/uxmpp_add_rebalance_strategy/9.2-1.sql"

ALTER TABLE ux_catalog.ux_dist_rebalance_strategy DROP COLUMN improvement_threshold;

-- the migration for get_rebalance_progress from 9.0-1 was the first one,
-- so it doesn't have a DROP. This is why we DROP manually here.
DROP FUNCTION ux_catalog.get_rebalance_progress;
#include "../udfs/get_rebalance_progress/9.0-1.sql"

CREATE OR REPLACE VIEW ux_catalog.uxmpp_shards AS
WITH shard_sizes AS (SELECT * FROM ux_catalog.uxmpp_shard_sizes())
SELECT
     ux_dist_shard.logicalrelid AS table_name,
     ux_dist_shard.shardid,
     shard_name(ux_dist_shard.logicalrelid, ux_dist_shard.shardid) as shard_name,
     CASE WHEN partkey IS NOT NULL THEN 'distributed' WHEN repmodel = 't' THEN 'reference' ELSE 'local' END AS uxmpp_table_type,
     colocationid AS colocation_id,
     ux_dist_node.nodename,
     ux_dist_node.nodeport,
     (SELECT size FROM shard_sizes WHERE
       shard_name(ux_dist_shard.logicalrelid, ux_dist_shard.shardid) = table_name
       OR
       ux_catalog.concat('public.', shard_name(ux_dist_shard.logicalrelid, ux_dist_shard.shardid)) = table_name
      LIMIT 1) as shard_size
FROM
   ux_dist_shard
JOIN
   ux_dist_placement
ON
   ux_dist_shard.shardid = ux_dist_placement.shardid
JOIN
   ux_dist_node
ON
   ux_dist_placement.groupid = ux_dist_node.groupid
JOIN
   ux_dist_partition
ON
   ux_dist_partition.logicalrelid = ux_dist_shard.logicalrelid
ORDER BY
   ux_dist_shard.logicalrelid::text, shardid
;

#include "../udfs/uxmpp_finish_ux_upgrade/10.0-1.sql"
CREATE FUNCTION uxmpp_internal.ux_dist_rebalance_strategy_enterprise_check()
  RETURNS TRIGGER
  LANGUAGE C
  AS 'MODULE_PATHNAME';
CREATE TRIGGER ux_dist_rebalance_strategy_enterprise_check_trigger
  BEFORE INSERT OR UPDATE OR DELETE OR TRUNCATE ON ux_dist_rebalance_strategy
  FOR EACH STATEMENT EXECUTE FUNCTION uxmpp_internal.ux_dist_rebalance_strategy_enterprise_check();

DROP PROCEDURE ux_catalog.uxmpp_cleanup_orphaned_shards();
