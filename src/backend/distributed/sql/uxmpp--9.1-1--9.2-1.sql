#include "udfs/read_intermediate_results/9.2-1.sql"
#include "udfs/fetch_intermediate_results/9.2-1.sql"
#include "udfs/worker_partition_query_result/9.2-1.sql"

ALTER TABLE ux_catalog.ux_dist_colocation ADD distributioncolumncollation oid;
UPDATE ux_catalog.ux_dist_colocation dc SET distributioncolumncollation = t.typcollation
	FROM ux_catalog.ux_type t WHERE t.oid = dc.distributioncolumntype;
UPDATE ux_catalog.ux_dist_colocation dc SET distributioncolumncollation = 0 WHERE distributioncolumncollation IS NULL;
ALTER TABLE ux_catalog.ux_dist_colocation ALTER COLUMN distributioncolumncollation SET NOT NULL;

DROP INDEX ux_dist_colocation_configuration_index;
-- distributioncolumntype should be listed first so that this index can be used for looking up reference tables' colocation id
CREATE INDEX ux_dist_colocation_configuration_index
ON ux_dist_colocation USING btree(distributioncolumntype, shardcount, replicationfactor, distributioncolumncollation);

CREATE TABLE uxmpp.ux_dist_rebalance_strategy(
    name name NOT NULL,
    default_strategy boolean NOT NULL DEFAULT false,
    shard_cost_function regproc NOT NULL,
    node_capacity_function regproc NOT NULL,
    shard_allowed_on_node_function regproc NOT NULL,
    default_threshold float4 NOT NULL,
    minimum_threshold float4 NOT NULL DEFAULT 0,
    UNIQUE(name)
);
ALTER TABLE uxmpp.ux_dist_rebalance_strategy SET SCHEMA ux_catalog;
GRANT SELECT ON ux_catalog.ux_dist_rebalance_strategy TO public;

#include "udfs/uxmpp_validate_rebalance_strategy_functions/9.2-1.sql"
#include "udfs/ux_dist_rebalance_strategy_trigger_func/9.2-1.sql"
CREATE TRIGGER ux_dist_rebalance_strategy_validation_trigger
  BEFORE INSERT OR UPDATE ON ux_dist_rebalance_strategy
  FOR EACH ROW EXECUTE PROCEDURE uxmpp_internal.ux_dist_rebalance_strategy_trigger_func();

#include "udfs/uxmpp_add_rebalance_strategy/9.2-1.sql"
#include "udfs/uxmpp_set_default_rebalance_strategy/9.2-1.sql"

#include "udfs/uxmpp_shard_cost_1/9.2-1.sql"
#include "udfs/uxmpp_shard_cost_by_disk_size/9.2-1.sql"
#include "udfs/uxmpp_node_capacity_1/9.2-1.sql"
#include "udfs/uxmpp_shard_allowed_on_node_true/9.2-1.sql"

INSERT INTO
    ux_catalog.ux_dist_rebalance_strategy(
        name,
        default_strategy,
        shard_cost_function,
        node_capacity_function,
        shard_allowed_on_node_function,
        default_threshold,
        minimum_threshold
    ) VALUES (
        'by_shard_count',
        true,
        'uxmpp_shard_cost_1',
        'uxmpp_node_capacity_1',
        'uxmpp_shard_allowed_on_node_true',
        0,
        0
    ), (
        'by_disk_size',
        false,
        'uxmpp_shard_cost_by_disk_size',
        'uxmpp_node_capacity_1',
        'uxmpp_shard_allowed_on_node_true',
        0.1,
        0.01
    );


CREATE FUNCTION uxmpp_internal.ux_dist_rebalance_strategy_enterprise_check()
  RETURNS TRIGGER
  LANGUAGE C
  AS 'MODULE_PATHNAME';
CREATE TRIGGER ux_dist_rebalance_strategy_enterprise_check_trigger
  BEFORE INSERT OR UPDATE OR DELETE OR TRUNCATE ON ux_dist_rebalance_strategy
  FOR EACH STATEMENT EXECUTE FUNCTION uxmpp_internal.ux_dist_rebalance_strategy_enterprise_check();


#include "udfs/master_drain_node/9.2-1.sql"
#include "udfs/rebalance_table_shards/9.2-1.sql"
#include "udfs/get_rebalance_table_shards_plan/9.2-1.sql"

#include "udfs/uxmpp_prepare_ux_upgrade/9.2-1.sql"
#include "udfs/uxmpp_finish_ux_upgrade/9.2-1.sql"
