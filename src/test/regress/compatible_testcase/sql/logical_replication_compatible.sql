SET uxmpp.next_shard_id TO 6830000;

CREATE SCHEMA logical_replication;
SET search_path TO logical_replication;

SET uxmpp.shard_count TO 4;
SET uxmpp.shard_replication_factor TO 1;

CREATE TABLE dist (
    id bigserial PRIMARY KEY
);

SELECT oid AS uxdb_oid FROM ux_roles where rolname = 'UXDB' \gset

SELECT create_distributed_table('DIST', 'ID');
INSERT INTO dist SELECT generate_series(1, 100);

SELECT 1 from uxmpp_add_node('localhost', :MASTER_PORT, groupId := 0);

-- Create a publiction and subscription (including replication slot) manually.
-- This allows us to test the cleanup logic at the start of the shard move.
\c - - - :WORKER_1_PORT
SET search_path TO logical_replication;
CREATE PUBLICATION uxmpp_shard_move_publication_:UXDB_OID FOR TABLE dist_6830000;

\c - - - :MASTER_PORT
SET search_path TO logical_replication;
CREATE TABLE dist_6830000(
    id bigserial PRIMARY KEY
);
\set connection_string '\'user=uxdb host=localhost port=' :WORKER_1_PORT ' dbname=regression\''
CREATE SUBSCRIPTION UXMPP_SHARD_MOVE_SUBSCRIPTION_:UXDB_OID
    CONNECTION :connection_string
    PUBLICATION uxmpp_shard_move_publication_:UXDB_OID
    WITH (enabled=false, slot_name=uxmpp_shard_move_slot_:UXDB_OID);


SELECT count(*) from ux_subscription;
SELECT count(*) from ux_publication;
SELECT count(*) from ux_replication_slots;
SELECT count(*) FROM dist;

\c - - - :WORKER_1_PORT
SET search_path TO logical_replication;

SELECT count(*) from ux_subscription;
SELECT count(*) from ux_publication;
SELECT count(*) from ux_replication_slots;
SELECT count(*) FROM dist;

\c - - - :MASTER_PORT
SET search_path TO logical_replication;

select uxmpp_move_shard_placement(6830002, 'localhost', :WORKER_1_PORT, 'localhost', :WORKER_2_PORT, 'FORCE_LOGICAL');

SELECT uxmpp_remove_node('localhost', :MASTER_PORT);

-- the subscription is still there, as there is no cleanup record for it
-- we have created it manually
SELECT count(*) from ux_subscription;
SELECT count(*) from ux_publication;
SELECT count(*) from ux_replication_slots;
SELECT count(*) from dist;

\c - - - :WORKER_1_PORT
SET search_path TO logical_replication;

-- the publication and repslot are still there, as there are no cleanup records for them
-- we have created them manually
SELECT count(*) from ux_subscription;
SELECT count(*) from ux_publication;
SELECT count(*) from ux_replication_slots;
SELECT count(*) from dist;

\c - - - :WORKER_2_PORT
SET search_path TO logical_replication;

SELECT count(*) from ux_subscription;
SELECT count(*) from ux_publication;
SELECT count(*) from ux_replication_slots;
SELECT count(*) from dist;

\c - - - :MASTER_PORT
SET search_path TO logical_replication;

SET client_min_messages TO WARNING;
ALTER SUBSCRIPTION UXMPP_SHARD_MOVE_SUBSCRIPTION_:UXDB_OID DISABLE;
ALTER SUBSCRIPTION UXMPP_SHARD_MOVE_SUBSCRIPTION_:UXDB_OID SET (slot_name = NONE);
DROP SUBSCRIPTION UXMPP_SHARD_MOVE_SUBSCRIPTION_:UXDB_OID;
DROP SCHEMA logical_replication CASCADE;
