SHOW uxmpp.enable_metadata_sync;

SELECT bool_and(metadatasynced) FROM ux_dist_node WHERE noderole = 'PRIMARY';

-- Show that ux_dist_object entities are same on all nodes
SELECT ux_identify_object_as_address(classid, objid, objsubid)::text
FROM ux_catalog.ux_dist_object
    EXCEPT
SELECT unnest(result::text[]) AS unnested_result
FROM run_command_on_workers($$SELECT array_agg(ux_identify_object_as_address(classid, objid, objsubid)) from ux_catalog.ux_dist_object$$);
