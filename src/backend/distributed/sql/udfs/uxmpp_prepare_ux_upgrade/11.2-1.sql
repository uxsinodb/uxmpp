CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_prepare_ux_upgrade()
    RETURNS void
    LANGUAGE pluxsql
    SET search_path = ux_catalog
    AS $cppu$
BEGIN

    DELETE FROM ux_depend WHERE
        objid IN (SELECT oid FROM ux_proc WHERE proname = 'array_cat_agg') AND
        refobjid IN (select oid from ux_extension where extname = 'uxmpp');
    --
    -- We are dropping the aggregates because uxdb 14 changed
    -- array_cat type from anyarray to anycompatiblearray. When
    -- uuxrading to ux14, specifically when running ux_restore on
    -- array_cat_agg we would get an error. So we drop the aggregate
    -- and create the right one on uxmpp_finish_ux_upgrade.

    DROP AGGREGATE IF EXISTS array_cat_agg(anyarray);
    DROP AGGREGATE IF EXISTS array_cat_agg(anycompatiblearray);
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
    DROP TABLE IF EXISTS public.ux_dist_cleanup;
    DROP TABLE IF EXISTS public.ux_dist_clock_logical_seq;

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
    CREATE TABLE public.ux_dist_cleanup AS SELECT * FROM ux_catalog.ux_dist_cleanup;
    -- enterprise catalog tables
    CREATE TABLE public.ux_dist_authinfo AS SELECT * FROM ux_catalog.ux_dist_authinfo;
    CREATE TABLE public.ux_dist_poolinfo AS SELECT * FROM ux_catalog.ux_dist_poolinfo;
    -- sequences
    CREATE TABLE public.ux_dist_clock_logical_seq AS SELECT last_value FROM ux_catalog.ux_dist_clock_logical_seq;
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
    FROM ux_catalog.ux_dist_object objects,
         ux_catalog.ux_identify_object_as_address(objects.classid, objects.objid, objects.objsubid) address;
END;
$cppu$;

COMMENT ON FUNCTION ux_catalog.uxmpp_prepare_ux_upgrade()
    IS 'perform tasks to copy uxmpp settings to a location that could later be restored after ux_upgrade is done';
