--  uxmpp--8.3-1--9.0-1

SET search_path = 'ux_catalog';

-- We swapped the groupid and nodeid sequences when creating ux_dist_node
ALTER TABLE ux_dist_node ALTER COLUMN groupid SET DEFAULT nextval ('ux_dist_groupid_seq');
ALTER TABLE ux_dist_node ALTER COLUMN nodeid SET DEFAULT nextval('ux_dist_node_nodeid_seq');

CREATE SCHEMA IF NOT EXISTS uxmpp_internal;

-- move uxmpp internal functions to uxmpp_internal to make space in the uxmpp schema for
-- our public interface
ALTER FUNCTION uxmpp.find_groupid_for_node SET SCHEMA uxmpp_internal;
ALTER FUNCTION uxmpp.ux_dist_node_trigger_func SET SCHEMA uxmpp_internal;
ALTER FUNCTION uxmpp.ux_dist_shard_placement_trigger_func SET SCHEMA uxmpp_internal;
ALTER FUNCTION uxmpp.refresh_isolation_tester_prepared_statement SET SCHEMA uxmpp_internal;
ALTER FUNCTION uxmpp.replace_isolation_tester_func SET SCHEMA uxmpp_internal;
ALTER FUNCTION uxmpp.restore_isolation_tester_func SET SCHEMA uxmpp_internal;

-- we can now safely grant usage on the uxmpp schema to use types
GRANT USAGE ON SCHEMA uxmpp TO public;

#include "udfs/ux_dist_shard_placement_trigger_func/9.0-1.sql"
#include "udfs/worker_create_or_replace_object/9.0-1.sql"

CREATE OR REPLACE FUNCTION ux_catalog.master_unmark_object_distributed(classid oid, objid oid, objsubid int)
    RETURNS void
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME', $$master_unmark_object_distributed$$;
COMMENT ON FUNCTION ux_catalog.master_unmark_object_distributed(classid oid, objid oid, objsubid int)
    IS 'remove an object address from uxmpp.ux_dist_object once the object has been deleted';

CREATE TABLE uxmpp.ux_dist_object (
	-- fields used for composite primary key
    classid oid NOT NULL,
    objid oid NOT NULL,
    objsubid integer NOT NULL,

    -- fields used for upgrades
    type text DEFAULT NULL,
    object_names text[] DEFAULT NULL,
    object_args text[] DEFAULT NULL,

    -- fields that are only valid for distributed
    -- functions/procedures
    distribution_argument_index int,
    colocationid int,

    CONSTRAINT ux_dist_object_pkey PRIMARY KEY (classid, objid, objsubid)
);

CREATE FUNCTION master_dist_object_cache_invalidate()
    RETURNS trigger
    LANGUAGE C
    AS 'MODULE_PATHNAME', $$master_dist_object_cache_invalidate$$;
COMMENT ON FUNCTION master_dist_object_cache_invalidate()
    IS 'register relcache invalidation for changed rows';
CREATE TRIGGER dist_object_cache_invalidate
    AFTER INSERT OR UPDATE OR DELETE
    ON uxmpp.ux_dist_object
    FOR EACH ROW EXECUTE PROCEDURE master_dist_object_cache_invalidate();

#include "udfs/create_distributed_function/9.0-1.sql"

#include "udfs/uxmpp_drop_trigger/9.0-1.sql"
#include "udfs/uxmpp_prepare_ux_upgrade/9.0-1.sql"
#include "udfs/uxmpp_finish_ux_upgrade/9.0-1.sql"

-- We truncate ux_dist_node during metadata syncing, but we do not want
-- this to cascade to ux_dist_poolinfo, which is generally maintained
-- by the operator.
ALTER TABLE ux_dist_poolinfo DROP CONSTRAINT ux_dist_poolinfo_nodeid_fkey;

--  if the rebalancer extension is still around, drop it before creating UXmpp functions
DROP EXTENSION IF EXISTS shard_rebalancer;

#include "udfs/get_rebalance_table_shards_plan/9.0-1.sql"
#include "udfs/replicate_table_shards/9.0-1.sql"
#include "udfs/rebalance_table_shards/9.0-1.sql"
#include "udfs/get_rebalance_progress/9.0-1.sql"

DROP FUNCTION master_add_node(text, integer, integer, noderole, name);
CREATE FUNCTION master_add_node(nodename text,
                                nodeport integer,
                                groupid integer default 0,
                                noderole noderole default 'primary',
                                nodecluster name default 'default')
  RETURNS INTEGER
  LANGUAGE C STRICT
  AS 'MODULE_PATHNAME', $$master_add_node$$;
COMMENT ON FUNCTION master_add_node(nodename text, nodeport integer,
                                    groupid integer, noderole noderole, nodecluster name)
  IS 'add node to the cluster';

DROP FUNCTION master_add_inactive_node(text, integer, integer, noderole, name);
CREATE FUNCTION master_add_inactive_node(nodename text,
                                         nodeport integer,
                                         groupid integer default 0,
                                         noderole noderole default 'primary',
                                         nodecluster name default 'default')
  RETURNS INTEGER
  LANGUAGE C STRICT
  AS 'MODULE_PATHNAME',$$master_add_inactive_node$$;
COMMENT ON FUNCTION master_add_inactive_node(nodename text,nodeport integer,
                                             groupid integer, noderole noderole,
                                             nodecluster name)
  IS 'prepare node by adding it to ux_dist_node';

DROP FUNCTION master_activate_node(text, integer);
CREATE FUNCTION master_activate_node(nodename text,
                                     nodeport integer)
    RETURNS INTEGER
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME',$$master_activate_node$$;
COMMENT ON FUNCTION master_activate_node(nodename text, nodeport integer)
    IS 'activate a node which is in the cluster';

DROP FUNCTION master_add_secondary_node(text, integer, text, integer, name);
CREATE FUNCTION master_add_secondary_node(nodename text,
                                          nodeport integer,
                                          primaryname text,
                                          primaryport integer,
                                          nodecluster name default 'default')
  RETURNS INTEGER
  LANGUAGE C STRICT
  AS 'MODULE_PATHNAME', $$master_add_secondary_node$$;
COMMENT ON FUNCTION master_add_secondary_node(nodename text, nodeport integer,
                                              primaryname text, primaryport integer,
                                              nodecluster name)
  IS 'add a secondary node to the cluster';


REVOKE ALL ON FUNCTION master_activate_node(text,int) FROM PUBLIC;
REVOKE ALL ON FUNCTION master_add_inactive_node(text,int,int,noderole,name) FROM PUBLIC;
REVOKE ALL ON FUNCTION master_add_node(text,int,int,noderole,name) FROM PUBLIC;
REVOKE ALL ON FUNCTION master_add_secondary_node(text,int,text,int,name) FROM PUBLIC;

ALTER TABLE ux_dist_node ADD COLUMN metadatasynced BOOLEAN DEFAULT FALSE;
COMMENT ON COLUMN ux_dist_node.metadatasynced IS
    'indicates whether the node has the most recent metadata';

CREATE FUNCTION worker_apply_sequence_command(create_sequence_command text,
                                              sequence_type_id regtype DEFAULT 'bigint'::regtype)
    RETURNS VOID
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME', $$worker_apply_sequence_command$$;
COMMENT ON FUNCTION worker_apply_sequence_command(text,regtype)
    IS 'create a sequence which produces globally unique values';

#include "udfs/uxmpp_isolation_test_session_is_blocked/9.0-1.sql"


CREATE FUNCTION ensure_truncate_trigger_is_after()
    RETURNS void
    LANGUAGE pluxsql
    SET search_path = ux_catalog
    AS $$
DECLARE
    table_name regclass;
    command text;
    trigger_name text;
BEGIN
    --
    -- register triggers
    --
    FOR table_name, trigger_name IN SELECT tgrelid::regclass, tgname
      FROM ux_dist_partition
      JOIN ux_trigger ON tgrelid=logicalrelid
      JOIN ux_class ON ux_class.oid=logicalrelid
      WHERE
        tgname LIKE 'truncate_trigger_%' AND tgfoid = 'uxmpp_truncate_trigger'::regproc
    LOOP
        command := ux_catalog.concat('drop trigger ', trigger_name, ' on ', table_name);
        EXECUTE command;
        command := ux_catalog.concat('create trigger ', trigger_name, ' after truncate on ', table_name, ' execute procedure ux_catalog.uxmpp_truncate_trigger()');
        EXECUTE command;
        command := ux_catalog.concat('update ux_trigger set tgisinternal = true where tgname = ', quote_literal(trigger_name));
        EXECUTE command;
    END LOOP;
END;
$$;

SELECT ensure_truncate_trigger_is_after();
DROP FUNCTION ensure_truncate_trigger_is_after;

-- This sequence is unused
DROP SEQUENCE ux_catalog.ux_dist_jobid_seq;

RESET search_path;
