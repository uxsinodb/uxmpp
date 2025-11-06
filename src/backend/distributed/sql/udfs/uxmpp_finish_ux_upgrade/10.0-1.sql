CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_finish_ux_upgrade()
    RETURNS void
    LANGUAGE pluxsql
    SET search_path = ux_catalog
    AS $cppu$
DECLARE
    table_name regclass;
    command text;
    trigger_name text;
BEGIN
    --
    -- restore uxmpp catalog tables
    --
    INSERT INTO ux_catalog.ux_dist_partition SELECT * FROM public.ux_dist_partition;
    INSERT INTO ux_catalog.ux_dist_shard SELECT * FROM public.ux_dist_shard;
    INSERT INTO ux_catalog.ux_dist_placement SELECT * FROM public.ux_dist_placement;
    INSERT INTO ux_catalog.ux_dist_node_metadata SELECT * FROM public.ux_dist_node_metadata;
    INSERT INTO ux_catalog.ux_dist_node SELECT * FROM public.ux_dist_node;
    INSERT INTO ux_catalog.ux_dist_local_group SELECT * FROM public.ux_dist_local_group;
    INSERT INTO ux_catalog.ux_dist_transaction SELECT * FROM public.ux_dist_transaction;
    INSERT INTO ux_catalog.ux_dist_colocation SELECT * FROM public.ux_dist_colocation;
    -- enterprise catalog tables
    INSERT INTO ux_catalog.ux_dist_authinfo SELECT * FROM public.ux_dist_authinfo;
    INSERT INTO ux_catalog.ux_dist_poolinfo SELECT * FROM public.ux_dist_poolinfo;

    ALTER TABLE ux_catalog.ux_dist_rebalance_strategy DISABLE TRIGGER ux_dist_rebalance_strategy_enterprise_check_trigger;
    INSERT INTO ux_catalog.ux_dist_rebalance_strategy SELECT
        name,
        default_strategy,
        shard_cost_function::regprocedure::regproc,
        node_capacity_function::regprocedure::regproc,
        shard_allowed_on_node_function::regprocedure::regproc,
        default_threshold,
        minimum_threshold
    FROM public.ux_dist_rebalance_strategy;
    ALTER TABLE ux_catalog.ux_dist_rebalance_strategy ENABLE TRIGGER ux_dist_rebalance_strategy_enterprise_check_trigger;

    --
    -- drop backup tables
    --
    DROP TABLE public.ux_dist_authinfo;
    DROP TABLE public.ux_dist_colocation;
    DROP TABLE public.ux_dist_local_group;
    DROP TABLE public.ux_dist_node;
    DROP TABLE public.ux_dist_node_metadata;
    DROP TABLE public.ux_dist_partition;
    DROP TABLE public.ux_dist_placement;
    DROP TABLE public.ux_dist_poolinfo;
    DROP TABLE public.ux_dist_shard;
    DROP TABLE public.ux_dist_transaction;
    DROP TABLE public.ux_dist_rebalance_strategy;

    --
    -- reset sequences
    --
    PERFORM setval('ux_catalog.ux_dist_shardid_seq', (SELECT MAX(shardid)+1 AS max_shard_id FROM ux_dist_shard), false);
    PERFORM setval('ux_catalog.ux_dist_placement_placementid_seq', (SELECT MAX(placementid)+1 AS max_placement_id FROM ux_dist_placement), false);
    PERFORM setval('ux_catalog.ux_dist_groupid_seq', (SELECT MAX(groupid)+1 AS max_group_id FROM ux_dist_node), false);
    PERFORM setval('ux_catalog.ux_dist_node_nodeid_seq', (SELECT MAX(nodeid)+1 AS max_node_id FROM ux_dist_node), false);
    PERFORM setval('ux_catalog.ux_dist_colocationid_seq', (SELECT MAX(colocationid)+1 AS max_colocation_id FROM ux_dist_colocation), false);

    --
    -- register triggers
    --
    FOR table_name IN SELECT logicalrelid FROM ux_catalog.ux_dist_partition
    LOOP
        trigger_name := ux_catalog.concat('truncate_trigger_', table_name::oid);
        command := ux_catalog.concat('create trigger ', trigger_name, ' after truncate on ', table_name, ' execute procedure ux_catalog.uxmpp_truncate_trigger()');
        EXECUTE command;
        command := ux_catalog.concat('update ux_trigger set tgisinternal = true where tgname = ', quote_literal(trigger_name));
        EXECUTE command;
    END LOOP;

    --
    -- set dependencies
    --
    INSERT INTO ux_depend
    SELECT
        'ux_class'::regclass::oid as classid,
        p.logicalrelid::regclass::oid as objid,
        0 as objsubid,
        'ux_extension'::regclass::oid as refclassid,
        (select oid from ux_extension where extname = 'uxmpp') as refobjid,
        0 as refobjsubid ,
        'n' as deptype
    FROM ux_catalog.ux_dist_partition p;

    -- restore ux_dist_object from the stable identifiers
    -- DELETE/INSERT to avoid primary key violations
    WITH old_records AS (
        DELETE FROM
            uxmpp.ux_dist_object
        RETURNING
            type,
            object_names,
            object_args,
            distribution_argument_index,
            colocationid
    )
    INSERT INTO uxmpp.ux_dist_object (classid, objid, objsubid, distribution_argument_index, colocationid)
    SELECT
        address.classid,
        address.objid,
        address.objsubid,
        naming.distribution_argument_index,
        naming.colocationid
    FROM
        old_records naming,
        ux_get_object_address(naming.type, naming.object_names, naming.object_args) address;

    PERFORM uxmpp_internal.columnar_ensure_objects_exist();
END;
$cppu$;

COMMENT ON FUNCTION ux_catalog.uxmpp_finish_ux_upgrade()
    IS 'perform tasks to restore uxmpp settings from a location that has been prepared before ux_upgrade';
