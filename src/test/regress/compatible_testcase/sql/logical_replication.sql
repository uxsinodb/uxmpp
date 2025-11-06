SET uxmpp.next_shard_id TO 6830000;

CREATE SCHEMA logical_replication;
SET search_path TO logical_replication;

SET uxmpp.shard_count TO 4;
SET uxmpp.shard_replication_factor TO 1;

CREATE TABLE dist (
    id bigserial PRIMARY KEY
);

SELECT oid AS uxdb_oid FROM ux_roles where rolname = 'uxdb' \gset

SELECT create_distributed_table('dist', 'id');
INSERT INTO dist SELECT generate_series(1, 100);

SELECT 1 from uxmpp_add_node('localhost', :master_port, groupId := 0);

-- Create a publiction and subscription (including replication slot) manually.
-- This allows us to test the cleanup logic at the start of the shard move.
\c - - - :worker_1_port
SET search_path TO logical_replication;
CREATE PUBLICATION uxmpp_shard_move_publication_:uxdb_oid FOR TABLE dist_6830000;

\c - - - :master_port
SET search_path TO logical_replication;
CREATE TABLE dist_6830000(
    id bigserial PRIMARY KEY
);
\set connection_string '\'user=uxdb host=localhost port=' :worker_1_port ' dbname=regression\''
CREATE SUBSCRIPTION uxmpp_shard_move_subscription_:uxdb_oid
    CONNECTION :connection_string
    PUBLICATION uxmpp_shard_move_publication_:uxdb_oid
    WITH (enabled=false, slot_name=uxmpp_shard_move_slot_:uxdb_oid);


SELECT count(*) from ux_subscription;
SELECT count(*) from ux_publication;
SELECT count(*) from ux_replication_slots;
SELECT count(*) FROM dist;

\c - - - :worker_1_port
SET search_path TO logical_replication;

SELECT count(*) from ux_subscription;
SELECT count(*) from ux_publication;
SELECT count(*) from ux_replication_slots;
SELECT count(*) FROM dist;

\c - - - :master_port
SET search_path TO logical_replication;

select uxmpp_move_shard_placement(6830002, 'localhost', :worker_1_port, 'localhost', :worker_2_port, 'force_logical');

SELECT uxmpp_remove_node('localhost', :master_port);

-- the subscription is still there, as there is no cleanup record for it
-- we have created it manually
SELECT count(*) from ux_subscription;
SELECT count(*) from ux_publication;
SELECT count(*) from ux_replication_slots;
SELECT count(*) from dist;

\c - - - :worker_1_port
SET search_path TO logical_replication;

-- the publication and repslot are still there, as there are no cleanup records for them
-- we have created them manually
SELECT count(*) from ux_subscription;
SELECT count(*) from ux_publication;
SELECT count(*) from ux_replication_slots;
SELECT count(*) from dist;

\c - - - :worker_2_port
SET search_path TO logical_replication;

SELECT count(*) from ux_subscription;
SELECT count(*) from ux_publication;
SELECT count(*) from ux_replication_slots;
SELECT count(*) from dist;

\c - - - :master_port
SET search_path TO logical_replication;

SET client_min_messages TO WARNING;
ALTER SUBSCRIPTION uxmpp_shard_move_subscription_:uxdb_oid DISABLE;
ALTER SUBSCRIPTION uxmpp_shard_move_subscription_:uxdb_oid SET (slot_name = NONE);
DROP SUBSCRIPTION uxmpp_shard_move_subscription_:uxdb_oid;
DROP SCHEMA logical_replication CASCADE;
