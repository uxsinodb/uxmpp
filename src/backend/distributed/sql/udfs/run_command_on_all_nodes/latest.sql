DROP FUNCTION IF EXISTS ux_catalog.run_command_on_all_nodes;

CREATE FUNCTION ux_catalog.run_command_on_all_nodes(command text, parallel bool default true, give_warning_for_connection_errors bool default false,
													OUT nodeid int, OUT success bool, OUT result text)
	RETURNS SETOF record
	LANGUAGE pluxsql
	AS $function$
DECLARE
	nodenames text[];
	ports int[];
	commands text[];
	current_node_is_in_metadata boolean;
	command_result_of_current_node text;
BEGIN
	WITH uxmpp_nodes AS (
		SELECT * FROM ux_dist_node
		WHERE isactive = 't' AND nodecluster = current_setting('uxmpp.cluster_name')
		AND (
			(current_setting('uxmpp.use_secondary_nodes') = 'never' AND noderole = 'primary')
			OR
			(current_setting('uxmpp.use_secondary_nodes') = 'always' AND noderole = 'secondary')
		)
		ORDER BY nodename, nodeport
	)
	SELECT array_agg(uxmpp_nodes.nodename), array_agg(uxmpp_nodes.nodeport), array_agg(command)
	INTO nodenames, ports, commands
	FROM uxmpp_nodes;

	SELECT count(*) > 0 FROM ux_dist_node
	WHERE isactive = 't'
	AND nodecluster = current_setting('uxmpp.cluster_name')
	AND groupid IN (SELECT groupid FROM ux_dist_local_group)
	INTO current_node_is_in_metadata;

	-- This will happen when we call this function on coordinator and
	-- the coordinator is not added to the metadata.
	-- We'll manually add current node to the lists to actually run on all nodes.
	-- But when the coordinator is not added to metadata and this function
	-- is called from a worker node, this will not be enough and we'll
	-- not be able run on all nodes.
	IF NOT current_node_is_in_metadata THEN
		SELECT
		array_append(nodenames, current_setting('uxmpp.local_hostname')),
		array_append(ports, current_setting('port')::int),
		array_append(commands, command)
		INTO nodenames, ports, commands;
	END IF;

	FOR nodeid, success, result IN
		SELECT coalesce(ux_dist_node.nodeid, 0) AS nodeid, mrow.success, mrow.result
		FROM master_run_on_worker(nodenames, ports, commands, parallel) mrow
		LEFT JOIN ux_dist_node ON mrow.node_name = ux_dist_node.nodename AND mrow.node_port = ux_dist_node.nodeport
	LOOP
		IF give_warning_for_connection_errors AND NOT success THEN
			RAISE WARNING 'Error on node with node id %: %', nodeid, result;
		END IF;
		RETURN NEXT;
	END LOOP;
END;
$function$;
