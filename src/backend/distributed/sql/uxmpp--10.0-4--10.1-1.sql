-- uxmpp--10.0-4--10.1-1

-- add the current database to the distributed objects if not already in there.
-- this is to reliably propagate some of the alter database commands that might be
-- supported.

INSERT INTO uxmpp.ux_dist_object SELECT
  'ux_catalog.ux_database'::regclass::oid AS oid,
  (SELECT oid FROM ux_database WHERE datname = current_database()) as objid,
  0 as objsubid
ON CONFLICT DO NOTHING;

--#include "../../columnar/sql/columnar--10.0-3--10.1-1.sql"
DO LANGUAGE PLUXSQL $check_columnar$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM ux_catalog.ux_extension AS e
             INNER JOIN ux_catalog.ux_depend AS d ON (d.refobjid = e.oid)
             INNER JOIN ux_catalog.ux_proc AS p ON (p.oid = d.objid)
             WHERE e.extname='uxmpp_columnar' and p.proname = 'columnar_handler'
  ) THEN
      #include "../../columnar/sql/columnar--10.0-3--10.1-1.sql"
  END IF;
END;
$check_columnar$;
#include "udfs/create_distributed_table/10.1-1.sql";
#include "udfs/worker_partitioned_relation_total_size/10.1-1.sql"
#include "udfs/worker_partitioned_relation_size/10.1-1.sql"
#include "udfs/worker_partitioned_table_size/10.1-1.sql"
#include "udfs/uxmpp_prepare_ux_upgrade/10.1-1.sql"
#include "udfs/uxmpp_finish_ux_upgrade/10.1-1.sql"
#include "udfs/uxmpp_local_disk_space_stats/10.1-1.sql"
#include "udfs/get_rebalance_table_shards_plan/10.1-1.sql"
#include "udfs/uxmpp_add_rebalance_strategy/10.1-1.sql"

ALTER TABLE ux_catalog.ux_dist_rebalance_strategy ADD COLUMN improvement_threshold float4 NOT NULL default 0;
UPDATE ux_catalog.ux_dist_rebalance_strategy SET improvement_threshold = 0.5 WHERE name = 'by_disk_size';

#include "udfs/get_rebalance_progress/10.1-1.sql"

-- use streaming replication when replication factor = 1
WITH replicated_shards AS (
    SELECT shardid
    FROM ux_dist_placement
    WHERE shardstate = 1 OR shardstate = 3
    GROUP BY shardid
    HAVING count(*) <> 1 ),
replicated_relations AS (
    SELECT DISTINCT logicalrelid
    FROM ux_dist_shard
    JOIN replicated_shards
    USING (shardid)
)
UPDATE ux_dist_partition
SET repmodel = 's'
WHERE repmodel = 'c'
    AND partmethod = 'h'
    AND logicalrelid NOT IN (SELECT * FROM replicated_relations);
#include "udfs/uxmpp_shards/10.1-1.sql"

DROP TRIGGER ux_dist_rebalance_strategy_enterprise_check_trigger ON ux_catalog.ux_dist_rebalance_strategy;
DROP FUNCTION uxmpp_internal.ux_dist_rebalance_strategy_enterprise_check();

#include "udfs/uxmpp_cleanup_orphaned_shards/10.1-1.sql"
