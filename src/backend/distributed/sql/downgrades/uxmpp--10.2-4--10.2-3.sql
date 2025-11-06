-- uxmpp--10.2-4--10.2-3

DROP FUNCTION ux_catalog.fix_all_partition_shard_index_names();
DROP FUNCTION ux_catalog.fix_partition_shard_index_names(regclass);
DROP FUNCTION ux_catalog.worker_fix_partition_shard_index_names(regclass, text, text);

#include "../udfs/uxmpp_finish_ux_upgrade/10.2-1.sql"

-- This needs to be done after downgrading uxmpp_finish_ux_upgrade. This is
-- because uxmpp_finish_ux_upgrade/10.2-4 depends on columnar_ensure_am_depends_catalog,
-- which is dropped by columnar--10.2-4--10.2-3.sql
#include "../../../columnar/sql/downgrades/columnar--10.2-4--10.2-3.sql"
