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


    IF substring(current_Setting('server_version'), '\d+')::int >= 14 THEN
    EXECUTE $cmd$
        -- disable propagation to prevent EnsureCoordinator errors
        -- the aggregate created here does not depend on UXmpp extension (yet)
        -- since we add the dependency with the next command
        SET uxmpp.enable_ddl_propagation TO OFF;
        CREATE AGGREGATE array_cat_agg(anycompatiblearray) (SFUNC = array_cat, STYPE = anycompatiblearray);
        COMMENT ON AGGREGATE array_cat_agg(anycompatiblearray)
        IS 'concatenate input arrays into a single array';
        RESET uxmpp.enable_ddl_propagation;
    $cmd$;
    ELSE
    EXECUTE $cmd$
        SET uxmpp.enable_ddl_propagation TO OFF;
        CREATE AGGREGATE array_cat_agg(anyarray) (SFUNC = array_cat, STYPE = anyarray);
        COMMENT ON AGGREGATE array_cat_agg(anyarray)
        IS 'concatenate input arrays into a single array';
        RESET uxmpp.enable_ddl_propagation;
    $cmd$;
    END IF;

    --
    -- UXmpp creates the array_cat_agg but because of a compatibility
    -- issue between ux13-ux14, we drop and create it during upgrade.
    -- And as UXmpp creates it, there needs to be a dependency to the
    -- UXmpp extension, so we create that dependency here.
    -- We are not using:
    --  ALTER EXENSION uxmpp DROP/CREATE AGGREGATE array_cat_agg
    -- because we don't have an easy way to check if the aggregate
    -- exists with anyarray type or anycompatiblearray type.

    INSERT INTO ux_depend
    SELECT
        'ux_proc'::regclass::oid as classid,
        (SELECT oid FROM ux_proc WHERE proname = 'array_cat_agg') as objid,
        0 as objsubid,
        'ux_extension'::regclass::oid as refclassid,
        (select oid from ux_extension where extname = 'uxmpp') as refobjid,
        0 as refobjsubid ,
        'e' as deptype;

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
    INSERT INTO ux_catalog.ux_dist_cleanup SELECT * FROM public.ux_dist_cleanup;
    -- enterprise catalog tables
    INSERT INTO ux_catalog.ux_dist_authinfo SELECT * FROM public.ux_dist_authinfo;
    INSERT INTO ux_catalog.ux_dist_poolinfo SELECT * FROM public.ux_dist_poolinfo;

    INSERT INTO ux_catalog.ux_dist_rebalance_strategy SELECT
        name,
        default_strategy,
        shard_cost_function::regprocedure::regproc,
        node_capacity_function::regprocedure::regproc,
        shard_allowed_on_node_function::regprocedure::regproc,
        default_threshold,
        minimum_threshold,
        improvement_threshold
    FROM public.ux_dist_rebalance_strategy;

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
    DROP TABLE public.ux_dist_cleanup;
    --
    -- reset sequences
    --
    PERFORM setval('ux_catalog.ux_dist_shardid_seq', (SELECT MAX(shardid)+1 AS max_shard_id FROM ux_dist_shard), false);
    PERFORM setval('ux_catalog.ux_dist_placement_placementid_seq', (SELECT MAX(placementid)+1 AS max_placement_id FROM ux_dist_placement), false);
    PERFORM setval('ux_catalog.ux_dist_groupid_seq', (SELECT MAX(groupid)+1 AS max_group_id FROM ux_dist_node), false);
    PERFORM setval('ux_catalog.ux_dist_node_nodeid_seq', (SELECT MAX(nodeid)+1 AS max_node_id FROM ux_dist_node), false);
    PERFORM setval('ux_catalog.ux_dist_colocationid_seq', (SELECT MAX(colocationid)+1 AS max_colocation_id FROM ux_dist_colocation), false);
    PERFORM setval('ux_catalog.ux_dist_operationid_seq', (SELECT MAX(operation_id)+1 AS max_operation_id FROM ux_dist_cleanup), false);
    PERFORM setval('ux_catalog.ux_dist_cleanup_recordid_seq', (SELECT MAX(record_id)+1 AS max_record_id FROM ux_dist_cleanup), false);
    PERFORM setval('ux_catalog.ux_dist_clock_logical_seq', (SELECT last_value FROM public.ux_dist_clock_logical_seq), false);
    DROP TABLE public.ux_dist_clock_logical_seq;



    --
    -- register triggers
    --
    FOR table_name IN SELECT logicalrelid FROM ux_catalog.ux_dist_partition JOIN ux_class ON (logicalrelid = oid) WHERE relkind <> 'f'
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

    -- set dependencies for columnar table access method
    PERFORM columnar_internal.columnar_ensure_am_depends_catalog();

    -- restore ux_dist_object from the stable identifiers
    TRUNCATE ux_catalog.ux_dist_object;
    INSERT INTO ux_catalog.ux_dist_object (classid, objid, objsubid, distribution_argument_index, colocationid)
    SELECT
        address.classid,
        address.objid,
        address.objsubid,
        naming.distribution_argument_index,
        naming.colocationid
    FROM
        public.ux_dist_object naming,
        ux_catalog.ux_get_object_address(naming.type, naming.object_names, naming.object_args) address;

    DROP TABLE public.ux_dist_object;
END;
$cppu$;

COMMENT ON FUNCTION ux_catalog.uxmpp_finish_ux_upgrade()
    IS 'perform tasks to restore uxmpp settings from a location that has been prepared before ux_upgrade';
