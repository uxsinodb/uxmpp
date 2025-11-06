CREATE TYPE uxmpp.split_shard_info AS (
    source_shard_id bigint,
    distribution_column text,
    child_shard_id bigint,
    shard_min_value text,
    shard_max_value text,
    node_id integer);
ALTER TYPE uxmpp.split_shard_info SET SCHEMA ux_catalog;
COMMENT ON TYPE ux_catalog.split_shard_info
    IS 'Stores split child shard information';

CREATE TYPE uxmpp.replication_slot_info AS(node_id integer, slot_owner text, slot_name text);
ALTER TYPE uxmpp.replication_slot_info SET SCHEMA ux_catalog;
COMMENT ON TYPE ux_catalog.replication_slot_info
    IS 'Replication slot information to be used for subscriptions during non blocking shard split';

CREATE OR REPLACE FUNCTION ux_catalog.worker_split_shard_replication_setup(
    splitShardInfo ux_catalog.split_shard_info[])
RETURNS setof ux_catalog.replication_slot_info
LANGUAGE C STRICT
AS 'MODULE_PATHNAME', $$worker_split_shard_replication_setup$$;
COMMENT ON FUNCTION ux_catalog.worker_split_shard_replication_setup(splitShardInfo ux_catalog.split_shard_info[])
    IS 'Replication setup for splitting a shard';

REVOKE ALL ON FUNCTION ux_catalog.worker_split_shard_replication_setup(ux_catalog.split_shard_info[]) FROM PUBLIC;
