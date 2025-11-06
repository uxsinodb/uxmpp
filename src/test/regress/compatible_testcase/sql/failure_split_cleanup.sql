-- The test excercises below failure scenarios
--1. Failure while creating publications
--2. Failure while creating shared memory segment
--3. Failure while creating replication slots
--4. Failure while enabling subscription
--5. Failure on polling last write-ahead log location reported to origin WAL sender
--6. Failure on dropping subscription
CREATE SCHEMA "uxmpp_failure_split_cleanup_schema";
SET search_path TO "uxmpp_failure_split_cleanup_schema";

SET uxmpp.next_shard_id TO 8981000;
SET uxmpp.next_placement_id TO 8610000;
SET uxmpp.next_operation_id TO 777;
SET uxmpp.next_cleanup_record_id TO 11;
SET uxmpp.shard_count TO 2;
SET uxmpp.shard_replication_factor TO 1;
SELECT ux_backend_pid() as pid \gset

-- cleanup any leftovers from previous tests so we get consistent output
SELECT public.wait_for_resource_cleanup();

-- Disable defer shard delete to stop auto cleanup.
ALTER SYSTEM SET uxmpp.defer_shard_delete_interval TO -1;
SELECT ux_reload_conf();

-- Connections on the proxy port(worker_2) are monitored
SELECT nodeid AS worker_1_node FROM ux_dist_node WHERE nodeport=:worker_1_port \gset
SELECT nodeid AS worker_2_node FROM ux_dist_node WHERE nodeport=:worker_2_proxy_port \gset

CREATE TABLE table_to_split(id int PRIMARY KEY, int_data int, data text);
SELECT create_distributed_table('table_to_split', 'id');

--1. Failure while creating publications
    SELECT uxmpp.mitmproxy('conn.onQuery(query="CREATE PUBLICATION .* FOR TABLE").killall()');
    SELECT ux_catalog.uxmpp_split_shard_by_split_points(
        8981000,
        ARRAY['-100000'],
        ARRAY[:worker_1_node, :worker_2_node],
        'force_logical');
    SELECT operation_id, object_type, object_name, node_group_id, policy_type
    FROM ux_dist_cleanup where operation_id = 777 ORDER BY object_name;

    -- we need to allow connection so that we can connect to proxy
    SELECT uxmpp.mitmproxy('conn.allow()');

    \c - - - :worker_2_proxy_port
    SET search_path TO "uxmpp_failure_split_cleanup_schema", public, ux_catalog;
    SET uxmpp.show_shards_for_app_name_prefixes = '*';
    -- Left over child shards
    SELECT relname FROM ux_class where relname LIKE '%table_to_split_%' AND relkind = 'r' order by relname;
    -- Left over publications
    SELECT pubname FROM ux_publication;
    -- Left over replication slots
    SELECT slot_name FROM ux_replication_slots;
    -- Left over subscriptions
    SELECT subname FROM ux_subscription;

    \c - uxdb - :master_port
    SELECT public.wait_for_resource_cleanup();
    SELECT operation_id, object_type, object_name, node_group_id, policy_type
    FROM ux_dist_cleanup where operation_id = 777 ORDER BY object_name;

    \c - - - :worker_2_proxy_port
    SET search_path TO "uxmpp_failure_split_cleanup_schema", public, ux_catalog;
    SET uxmpp.show_shards_for_app_name_prefixes = '*';
    -- Empty child shards after cleanup
    SELECT relname FROM ux_class where relname LIKE '%table_to_split_%' AND relkind = 'r' order by relname;
    -- Empty publications
    SELECT pubname FROM ux_publication;
    -- Empty replication slot table
    SELECT slot_name FROM ux_replication_slots;
    -- Empty subscriptions
    SELECT subname FROM ux_subscription;

--2. Failure while creating shared memory segment
    \c - uxdb - :master_port
    SET uxmpp.next_shard_id TO 8981002;
    SET uxmpp.next_operation_id TO 777;
    SET uxmpp.next_cleanup_record_id TO 11;

    SELECT uxmpp.mitmproxy('conn.onQuery(query="SELECT \* FROM ux_catalog.worker_split_shard_replication_setup\(.*").killall()');

    -- set log level to prevent flakiness
    SET client_min_messages TO ERROR;
    SELECT ux_catalog.uxmpp_split_shard_by_split_points(
        8981000,
        ARRAY['-100000'],
        ARRAY[:worker_1_node, :worker_2_node],
        'force_logical');
    RESET client_min_messages;

    SELECT operation_id, object_type, object_name, node_group_id, policy_type
    FROM ux_dist_cleanup where operation_id = 777 ORDER BY object_name;
    -- we need to allow connection so that we can connect to proxy
    SELECT uxmpp.mitmproxy('conn.allow()');

    \c - - - :worker_2_proxy_port
    SET search_path TO "uxmpp_failure_split_cleanup_schema", public, ux_catalog;
    SET uxmpp.show_shards_for_app_name_prefixes = '*';
    -- Left over child shards
    SELECT relname FROM ux_class where relname LIKE '%table_to_split_%' AND relkind = 'r' order by relname;
    -- Left over publications
    SELECT pubname FROM ux_publication;
    -- Left over replication slots
    SELECT slot_name FROM ux_replication_slots;
    -- Left over subscriptions
    SELECT subname FROM ux_subscription;

    \c - uxdb - :master_port
    SELECT public.wait_for_resource_cleanup();
    SELECT operation_id, object_type, object_name, node_group_id, policy_type
    FROM ux_dist_cleanup where operation_id = 777 ORDER BY object_name;

    \c - - - :worker_2_proxy_port
    SET search_path TO "uxmpp_failure_split_cleanup_schema", public, ux_catalog;
    SET uxmpp.show_shards_for_app_name_prefixes = '*';
    -- Empty child shards after cleanup
    SELECT relname FROM ux_class where relname LIKE '%table_to_split_%' AND relkind = 'r' order by relname;
    -- Empty publications
    SELECT pubname FROM ux_publication;
    -- Empty replication slot table
    SELECT slot_name FROM ux_replication_slots;
    -- Empty subscriptions
    SELECT subname FROM ux_subscription;

--3. Failure while executing 'CREATE_REPLICATION_SLOT' for Snapshot.
    \c - uxdb - :master_port
    SET uxmpp.next_shard_id TO 8981002;
    SET uxmpp.next_operation_id TO 777;
    SET uxmpp.next_cleanup_record_id TO 11;

    SELECT uxmpp.mitmproxy('conn.onQuery(query="CREATE_REPLICATION_SLOT .* LOGICAL .* EXPORT_SNAPSHOT.*").killall()');
    SELECT ux_catalog.uxmpp_split_shard_by_split_points(
        8981000,
        ARRAY['-100000'],
        ARRAY[:worker_1_node, :worker_2_node],
        'force_logical');
    SELECT operation_id, object_type, object_name, node_group_id, policy_type
    FROM ux_dist_cleanup where operation_id = 777 ORDER BY object_name;
    -- we need to allow connection so that we can connect to proxy
    SELECT uxmpp.mitmproxy('conn.allow()');

    \c - - - :worker_2_proxy_port
    SET search_path TO "uxmpp_failure_split_cleanup_schema", public, ux_catalog;
    SET uxmpp.show_shards_for_app_name_prefixes = '*';
    -- Left over child shards
    SELECT relname FROM ux_class where relname LIKE '%table_to_split_%' AND relkind = 'r' order by relname;
    -- Left over publications
    SELECT pubname FROM ux_publication;
    -- Left over replication slots
    SELECT slot_name FROM ux_replication_slots;
    -- Left over subscriptions
    SELECT subname FROM ux_subscription;

    \c - uxdb - :master_port
    SELECT public.wait_for_resource_cleanup();
    SELECT operation_id, object_type, object_name, node_group_id, policy_type
    FROM ux_dist_cleanup where operation_id = 777 ORDER BY object_name;

    \c - - - :worker_2_proxy_port
    SET search_path TO "uxmpp_failure_split_cleanup_schema", public, ux_catalog;
    SET uxmpp.show_shards_for_app_name_prefixes = '*';
    -- Empty child shards after cleanup
    SELECT relname FROM ux_class where relname LIKE '%table_to_split_%' AND relkind = 'r' order by relname;
    -- Empty publications
    SELECT pubname FROM ux_publication;
    -- Empty replication slot table
    SELECT slot_name FROM ux_replication_slots;
    -- Empty subscriptions
    SELECT subname FROM ux_subscription;

--4. Failure while enabling subscription
    \c - uxdb - :master_port
    SET uxmpp.next_shard_id TO 8981002;
    SET uxmpp.next_operation_id TO 777;
    SET uxmpp.next_cleanup_record_id TO 11;

    SELECT uxmpp.mitmproxy('conn.onQuery(query="ALTER SUBSCRIPTION .* ENABLE").killall()');
    SELECT ux_catalog.uxmpp_split_shard_by_split_points(
        8981000,
        ARRAY['-100000'],
        ARRAY[:worker_1_node, :worker_2_node],
        'force_logical');
    SELECT operation_id, object_type, object_name, node_group_id, policy_type
    FROM ux_dist_cleanup where operation_id = 777 ORDER BY object_name;
    -- we need to allow connection so that we can connect to proxy
    SELECT uxmpp.mitmproxy('conn.allow()');

    \c - - - :worker_2_proxy_port
    SET search_path TO "uxmpp_failure_split_cleanup_schema", public, ux_catalog;
    SET uxmpp.show_shards_for_app_name_prefixes = '*';
    -- Left over child shards
    SELECT relname FROM ux_class where relname LIKE '%table_to_split_%' AND relkind = 'r' order by relname;
    -- Left over publications
    SELECT pubname FROM ux_publication;
    -- Left over replication slots
    SELECT slot_name FROM ux_replication_slots;
    -- Left over subscriptions
    SELECT subname FROM ux_subscription;

    \c - uxdb - :master_port
    SELECT public.wait_for_resource_cleanup();
    SELECT operation_id, object_type, object_name, node_group_id, policy_type
    FROM ux_dist_cleanup where operation_id = 777 ORDER BY object_name;

    \c - - - :worker_2_proxy_port
    SET search_path TO "uxmpp_failure_split_cleanup_schema", public, ux_catalog;
    SET uxmpp.show_shards_for_app_name_prefixes = '*';
    -- Empty child shards after cleanup
    SELECT relname FROM ux_class where relname LIKE '%table_to_split_%' AND relkind = 'r' order by relname;
    -- Empty publications
    SELECT pubname FROM ux_publication;
    -- Empty replication slot table
    SELECT slot_name FROM ux_replication_slots;
    -- Empty subscriptions
    SELECT subname FROM ux_subscription;

--5. Failure on polling last write-ahead log location reported to origin WAL sender
    \c - uxdb - :master_port
    SET uxmpp.next_shard_id TO 8981002;
    SET uxmpp.next_operation_id TO 777;
    SET uxmpp.next_cleanup_record_id TO 11;

    SELECT uxmpp.mitmproxy('conn.onQuery(query="^SELECT min\(latest_end_lsn").killall()');
    SELECT ux_catalog.uxmpp_split_shard_by_split_points(
        8981000,
        ARRAY['-100000'],
        ARRAY[:worker_1_node, :worker_2_node],
        'force_logical');
    SELECT operation_id, object_type, object_name, node_group_id, policy_type
    FROM ux_dist_cleanup where operation_id = 777 ORDER BY object_name;
    -- we need to allow connection so that we can connect to proxy
    SELECT uxmpp.mitmproxy('conn.allow()');

    \c - - - :worker_2_proxy_port
    SET search_path TO "uxmpp_failure_split_cleanup_schema", public, ux_catalog;
    SET uxmpp.show_shards_for_app_name_prefixes = '*';
    -- Left over child shards
    SELECT relname FROM ux_class where relname LIKE '%table_to_split_%' AND relkind = 'r' order by relname;
    -- Left over publications
    SELECT pubname FROM ux_publication;
    -- Left over replication slots
    SELECT slot_name FROM ux_replication_slots;
    -- Left over subscriptions
    SELECT subname FROM ux_subscription;

    \c - uxdb - :master_port
    SELECT public.wait_for_resource_cleanup();
    SELECT operation_id, object_type, object_name, node_group_id, policy_type
    FROM ux_dist_cleanup where operation_id = 777 ORDER BY object_name;

    \c - - - :worker_2_proxy_port
    SET search_path TO "uxmpp_failure_split_cleanup_schema", public, ux_catalog;
    SET uxmpp.show_shards_for_app_name_prefixes = '*';
    -- Empty child shards after cleanup
    SELECT relname FROM ux_class where relname LIKE '%table_to_split_%' AND relkind = 'r' order by relname;
    -- Empty publications
    SELECT pubname FROM ux_publication;
    -- Empty replication slot table
    SELECT slot_name FROM ux_replication_slots;
    -- Empty subscriptions
    SELECT subname FROM ux_subscription;

--6. Failure on dropping subscription
    \c - uxdb - :master_port
    SET uxmpp.next_shard_id TO 8981002;
    SET uxmpp.next_operation_id TO 777;
    SET uxmpp.next_cleanup_record_id TO 11;

    SELECT uxmpp.mitmproxy('conn.onQuery(query="^DROP SUBSCRIPTION").killall()');
    SELECT ux_catalog.uxmpp_split_shard_by_split_points(
        8981000,
        ARRAY['-100000'],
        ARRAY[:worker_1_node, :worker_2_node],
        'force_logical');

    SELECT operation_id, object_type, object_name, node_group_id, policy_type
    FROM ux_dist_cleanup where operation_id = 777 ORDER BY object_name;
    SELECT relname FROM ux_class where relname LIKE '%table_to_split_%' AND relkind = 'r' order by relname;
    -- we need to allow connection so that we can connect to proxy
    SELECT uxmpp.mitmproxy('conn.allow()');

    \c - - - :worker_2_proxy_port
    SET search_path TO "uxmpp_failure_split_cleanup_schema", public, ux_catalog;
    SET uxmpp.show_shards_for_app_name_prefixes = '*';
    -- Left over child shards
    SELECT relname FROM ux_class where relname LIKE '%table_to_split_%' AND relkind = 'r' order by relname;
    -- Left over publications
    SELECT pubname FROM ux_publication;
    -- Left over replication slots
    SELECT slot_name FROM ux_replication_slots;
    -- Left over subscriptions
    SELECT subname FROM ux_subscription;

    \c - uxdb - :master_port
    SELECT public.wait_for_resource_cleanup();
    SELECT operation_id, object_type, object_name, node_group_id, policy_type
    FROM ux_dist_cleanup where operation_id = 777 ORDER BY object_name;

    \c - - - :worker_2_proxy_port
    SET search_path TO "uxmpp_failure_split_cleanup_schema", public, ux_catalog;
    SET uxmpp.show_shards_for_app_name_prefixes = '*';
    -- Empty child shards after cleanup
    SELECT relname FROM ux_class where relname LIKE '%table_to_split_%' AND relkind = 'r' order by relname;
    -- Empty publications
    SELECT pubname FROM ux_publication;
    -- Empty replication slot table
    SELECT slot_name FROM ux_replication_slots;
    -- Empty subscriptions
    SELECT subname FROM ux_subscription;

-- Cleanup
\c - uxdb - :master_port

SET client_min_messages TO WARNING;
DROP SCHEMA "uxmpp_failure_split_cleanup_schema" CASCADE;
-- Cleanup
