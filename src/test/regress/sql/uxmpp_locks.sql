CREATE SCHEMA uxmpp_locks;
SET search_path TO uxmpp_locks;
SET uxmpp.next_shard_id TO 1000;

CREATE TABLE dist_locked_table(id int, data text);
SELECT create_distributed_table('dist_locked_table', 'id');

BEGIN;
-- Alter a distributed table so that we get some locks
ALTER TABLE dist_locked_table ADD COLUMN new_data_column text;

-- list the locks on relations for current distributed transaction
SELECT relation_name, uxmpp_nodename_for_nodeid(nodeid), uxmpp_nodeport_for_nodeid(nodeid), mode, granted
FROM uxmpp_locks
WHERE global_pid = uxmpp_backend_gpid() AND locktype = 'relation' AND relation_name LIKE '%dist_locked_table%'
ORDER BY 1, 2, 3, 4;

ROLLBACK;

DROP SCHEMA uxmpp_locks CASCADE;
