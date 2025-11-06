--2114 9.2-2
--C 10.2-4
--2122 11.2-1

--8.0-1修改
ALTER TABLE ux_catalog.ux_dist_node
ALTER COLUMN nodeport SET DEFAULT 52025;


DO $$ 
DECLARE
    sql_statement text;
    current_version_string text;
    partitioned_table_exists bool := false;
BEGIN
    SELECT extversion INTO current_version_string FROM ux_extension WHERE extname = 'uxmpp';
    SELECT count(*) > 0 INTO partitioned_table_exists FROM ux_dist_partition p JOIN ux_class c ON p.logicalrelid = c.oid WHERE c.relkind = 'p';

    IF (SELECT metadata ->> 'server_id' IS NULL FROM ux_catalog.ux_dist_node_metadata) THEN
        UPDATE ux_catalog.ux_dist_node_metadata SET metadata = jsonb_set(metadata, array['server_id'], to_jsonb((uxmpp_server_id()::text)), true);
    END IF;
    
    IF (SELECT metadata ->> 'last_upgrade_version' IS NULL FROM ux_catalog.ux_dist_node_metadata) THEN
        UPDATE ux_catalog.ux_dist_node_metadata SET metadata = jsonb_set(metadata, array['last_upgrade_version'], to_jsonb(current_version_string), true);
    END IF;
    
    IF (SELECT metadata ->> 'partitioned_uxmpp_table_exists_pre_11' IS NULL FROM ux_catalog.ux_dist_node_metadata) THEN
        UPDATE ux_catalog.ux_dist_node_metadata SET metadata = jsonb_set(metadata, array['partitioned_uxmpp_table_exists_pre_11'], to_jsonb(partitioned_table_exists), true);
    END IF;
END
$$ LANGUAGE pluxsql;

DO $$ 
DECLARE
    v1 character varying(100);
BEGIN
    SELECT current_setting('running_mode') INTO v1;

    IF EXISTS (SELECT 1 FROM information_schema.columns WHERE information_schema.columns.table_name = 'uxmpp_tables' AND information_schema.columns.table_schema = 'public') THEN
        drop view public.uxmpp_tables;
    END IF;

    IF upper(v1)='COMPATIBLE' THEN
        IF EXISTS (select 1 from ux_depend where DEPTYPE = upper('e')) THEN
            UPDATE ux_depend SET DEPTYPE = 'e' WHERE DEPTYPE = UPPER('e');
        END IF;
    END IF;

END
$$ LANGUAGE pluxsql;

CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_jsonb_concatenate(state jsonb, val jsonb)
	RETURNS jsonb
	LANGUAGE SQL
AS $function$
	SELECT CASE
		WHEN val IS NULL THEN state
		WHEN jsonb_typeof(state) = 'null' THEN val
		ELSE ux_catalog.jsonb_concat(state, val)
	END;
$function$;

--9.0.1--10.0.4
CREATE OR REPLACE FUNCTION ux_catalog.fix_pre_uxmpp10_partitioned_table_constraint_names()
  RETURNS SETOF regclass
  LANGUAGE pluxsql
  AS $$
DECLARE
	oid regclass;
BEGIN
    FOR oid IN SELECT c.oid
            FROM ux_dist_partition p
            JOIN ux_class c ON p.logicalrelid = c.oid
			JOIN ux_namespace n ON c.relnamespace = n.oid
        WHERE c.relkind = 'p'
		ORDER BY n.nspname, c.relname
    LOOP
        EXECUTE ux_catalog.concat('SELECT fix_pre_uxmpp10_partitioned_table_constraint_names( ', quote_literal(oid), ' )');
        RETURN NEXT oid;
    END LOOP;
    RETURN;
END;
$$;
COMMENT ON FUNCTION ux_catalog.fix_pre_uxmpp10_partitioned_table_constraint_names()
  IS 'fix constraint names on all partition shards';


--10.1-1--10.2-1
#include "udfs/get_missing_time_partition_ranges/10.2-1.sql"
#include "udfs/fix_all_partition_shard_index_names/10.2-4.sql"

--11.0-1--11.0-2
CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_is_master()
 RETURNS bool
 LANGUAGE c
 STRICT
AS 'MODULE_PATHNAME', $$uxmpp_is_master$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_is_master()
 IS 'returns whether the current node is a master';

--11.0-4--11.1-1
CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_locks (
    OUT global_pid bigint,
    OUT nodeid int,
    OUT locktype text,
    OUT database oid,
    OUT relation oid,
    OUT relation_name text,
    OUT page integer,
    OUT tuple smallint,
    OUT virtualxid text,
    OUT transactionid xid,
    OUT classid oid,
    OUT objid oid,
    OUT objsubid smallint,
    OUT virtualtransaction text,
    OUT pid integer,
    OUT mode text,
    OUT granted boolean,
    OUT fastpath boolean,
    OUT waitstart timestamp with time zone
)
    RETURNS SETOF record
    LANGUAGE pluxsql
    AS $function$
BEGIN
    RETURN QUERY
    SELECT *
    FROM jsonb_to_recordset((
        SELECT
            jsonb_agg(all_uxmpp_locks_rows_as_jsonb.uxmpp_locks_row_as_jsonb)::jsonb
        FROM (
            SELECT
                ux_catalog.jsonb_concat(jsonb_array_elements(run_command_on_all_nodes.result::jsonb)::jsonb,
                    (ux_catalog.concat('{"nodeid":', run_command_on_all_nodes.nodeid, '}'))::jsonb) AS uxmpp_locks_row_as_jsonb
            FROM
                run_command_on_all_nodes (
                    $$
                        SELECT
                            coalesce(to_jsonb (array_agg(uxmpp_locks_from_one_node.*)), '[{}]'::jsonb)
                        FROM (
                            SELECT
                                global_pid, ux_locks.relation::regclass::text AS relation_name, ux_locks.*
                            FROM ux_locks
                        LEFT JOIN get_all_active_transactions () ON process_id = pid) AS uxmpp_locks_from_one_node;
                    $$,
                    parallel:= TRUE,
                    give_warning_for_connection_errors:= TRUE)
            WHERE
                success = 't')
        AS all_uxmpp_locks_rows_as_jsonb))
AS (
    global_pid bigint,
    nodeid int,
    locktype text,
    database oid,
    relation oid,
    relation_name text,
    page integer,
    tuple smallint,
    virtualxid text,
    transactionid xid,
    classid oid,
    objid oid,
    objsubid smallint,
    virtualtransaction text,
    pid integer,
    mode text,
    granted boolean,
    fastpath boolean,
    waitstart timestamp with time zone
);
END;
$function$;

#include "udfs/uxmpp_job_status/11.2-1.sql"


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

    
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE information_schema.columns.table_name = 'ux_dist_cleanup' AND information_schema.columns.table_schema = 'public') THEN
        EXECUTE 'CREATE TABLE public.ux_dist_cleanup AS SELECT * FROM ux_catalog.ux_dist_cleanup';
    END IF;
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

    IF EXISTS (SELECT 1 FROM information_schema.columns WHERE information_schema.columns.table_name = 'ux_dist_clock_logical_seq' AND information_schema.columns.table_schema = 'public') THEN
        PERFORM setval('ux_catalog.ux_dist_clock_logical_seq', (SELECT last_value FROM public.ux_dist_clock_logical_seq), false);
        DROP TABLE public.ux_dist_clock_logical_seq;
    END IF;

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

#include "udfs/uxmpp_tables/11.1-1.sql"