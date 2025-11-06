CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_prepare_ux_upgrade()
    RETURNS void
    LANGUAGE pluxsql
    SET search_path = ux_catalog
    AS $cppu$
BEGIN
    --
    -- Drop existing backup tables
    --
    DROP TABLE IF EXISTS public.ux_dist_partition;
    DROP TABLE IF EXISTS public.ux_dist_shard;
    DROP TABLE IF EXISTS public.ux_dist_placement;
    DROP TABLE IF EXISTS public.ux_dist_node_metadata;
    DROP TABLE IF EXISTS public.ux_dist_node;
    DROP TABLE IF EXISTS public.ux_dist_local_group;
    DROP TABLE IF EXISTS public.ux_dist_transaction;
    DROP TABLE IF EXISTS public.ux_dist_colocation;
    DROP TABLE IF EXISTS public.ux_dist_authinfo;
    DROP TABLE IF EXISTS public.ux_dist_poolinfo;
    DROP TABLE IF EXISTS public.ux_dist_rebalance_strategy;
    DROP TABLE IF EXISTS public.ux_dist_object;

    --
    -- backup uxmpp catalog tables
    --
    CREATE TABLE public.ux_dist_partition AS SELECT * FROM ux_catalog.ux_dist_partition;
    CREATE TABLE public.ux_dist_shard AS SELECT * FROM ux_catalog.ux_dist_shard;
    CREATE TABLE public.ux_dist_placement AS SELECT * FROM ux_catalog.ux_dist_placement;
    CREATE TABLE public.ux_dist_node_metadata AS SELECT * FROM ux_catalog.ux_dist_node_metadata;
    CREATE TABLE public.ux_dist_node AS SELECT * FROM ux_catalog.ux_dist_node;
    CREATE TABLE public.ux_dist_local_group AS SELECT * FROM ux_catalog.ux_dist_local_group;
    CREATE TABLE public.ux_dist_transaction AS SELECT * FROM ux_catalog.ux_dist_transaction;
    CREATE TABLE public.ux_dist_colocation AS SELECT * FROM ux_catalog.ux_dist_colocation;
    -- enterprise catalog tables
    CREATE TABLE public.ux_dist_authinfo AS SELECT * FROM ux_catalog.ux_dist_authinfo;
    CREATE TABLE public.ux_dist_poolinfo AS SELECT * FROM ux_catalog.ux_dist_poolinfo;
    CREATE TABLE public.ux_dist_rebalance_strategy AS SELECT
        name,
        default_strategy,
        shard_cost_function::regprocedure::text,
        node_capacity_function::regprocedure::text,
        shard_allowed_on_node_function::regprocedure::text,
        default_threshold,
        minimum_threshold,
        improvement_threshold
    FROM ux_catalog.ux_dist_rebalance_strategy;

    -- store upgrade stable identifiers on ux_dist_object catalog
    CREATE TABLE public.ux_dist_object AS SELECT
       address.type,
       address.object_names,
       address.object_args,
       objects.distribution_argument_index,
       objects.colocationid
    FROM uxmpp.ux_dist_object objects,
         ux_catalog.ux_identify_object_as_address(objects.classid, objects.objid, objects.objsubid) address;
END;
$cppu$;

COMMENT ON FUNCTION ux_catalog.uxmpp_prepare_ux_upgrade()
    IS 'perform tasks to copy uxmpp settings to a location that could later be restored after ux_upgrade is done';
