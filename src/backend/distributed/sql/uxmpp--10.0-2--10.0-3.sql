-- uxmpp--10.0-2--10.0-3

#include "udfs/uxmpp_update_table_statistics/10.0-3.sql"

CREATE OR REPLACE FUNCTION master_update_table_statistics(relation regclass)
RETURNS VOID
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME', $$uxmpp_update_table_statistics$$;
COMMENT ON FUNCTION ux_catalog.master_update_table_statistics(regclass)
	IS 'updates shard statistics of the given table';

CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_get_active_worker_nodes(OUT node_name text, OUT node_port bigint)
    RETURNS SETOF record
    LANGUAGE C STRICT ROWS 100
    AS 'MODULE_PATHNAME', $$uxmpp_get_active_worker_nodes$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_get_active_worker_nodes()
    IS 'fetch set of active worker nodes';

