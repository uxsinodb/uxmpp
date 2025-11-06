#include "../udfs/uxmpp_shards_on_worker/11.0-1.sql"
#include "../udfs/uxmpp_shard_indexes_on_worker/11.0-1.sql"
#include "../udfs/uxmpp_finalize_upgrade_to_uxmpp11/11.0-1.sql"

DROP FUNCTION  ux_catalog.uxmpp_disable_node(text, integer, bool);
CREATE FUNCTION ux_catalog.uxmpp_disable_node(nodename text, nodeport integer, force bool default false)
    RETURNS void
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME', $$uxmpp_disable_node$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_disable_node(nodename text, nodeport integer, force bool)
    IS 'removes node from the cluster temporarily';

REVOKE ALL ON FUNCTION ux_catalog.uxmpp_disable_node(text,int, bool) FROM PUBLIC;

DROP FUNCTION ux_catalog.uxmpp_is_coordinator();
DROP FUNCTION ux_catalog.uxmpp_is_master();
DROP FUNCTION ux_catalog.run_command_on_coordinator(text,boolean);

DROP FUNCTION ux_catalog.start_metadata_sync_to_all_nodes();
DROP PROCEDURE ux_catalog.uxmpp_finish_uxmpp_upgrade();
