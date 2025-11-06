#include "udfs/worker_create_schema/9.2-2.sql"

-- reserve UINT32_MAX (4294967295) for a special node
ALTER SEQUENCE ux_catalog.ux_dist_node_nodeid_seq MAXVALUE 4294967294;
