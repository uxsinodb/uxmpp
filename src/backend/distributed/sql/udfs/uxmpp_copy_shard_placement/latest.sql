-- uxmpp_copy_shard_placement, but with nodeid
CREATE FUNCTION ux_catalog.uxmpp_copy_shard_placement(
	shard_id bigint,
	source_node_id integer,
	target_node_id integer,
	transfer_mode uxmpp.shard_transfer_mode default 'auto')
RETURNS void
LANGUAGE C STRICT
AS 'MODULE_PATHNAME', $$uxmpp_copy_shard_placement_with_nodeid$$;

COMMENT ON FUNCTION ux_catalog.uxmpp_copy_shard_placement(
	shard_id bigint,
	source_node_id integer,
	target_node_id integer,
	transfer_mode uxmpp.shard_transfer_mode)
IS 'copy a shard from the source node to the destination node';

CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_copy_shard_placement(
	shard_id bigint,
	source_node_name text,
	source_node_port integer,
	target_node_name text,
	target_node_port integer,
	transfer_mode uxmpp.shard_transfer_mode default 'auto')
RETURNS void
LANGUAGE C STRICT
AS 'MODULE_PATHNAME', $$uxmpp_copy_shard_placement$$;

COMMENT ON FUNCTION ux_catalog.uxmpp_copy_shard_placement(shard_id bigint,
	source_node_name text,
	source_node_port integer,
	target_node_name text,
	target_node_port integer,
	shard_transfer_mode uxmpp.shard_transfer_mode)
IS 'copy a shard from the source node to the destination node';
