-- uxmpp_locks combines the ux_locks views from all nodes and adds global_pid, nodeid, and
-- relation_name. The columns of uxmpp_locks don't change based on the Uxdb version,
-- however the ux_locks's columns do. Uxdb 14 added one more column to ux_locks
-- (waitstart timestamptz). uxmpp_locks has the most expansive column set, including the
-- newly added column. If uxmpp_locks is queried in a Uxdb version where ux_locks
-- doesn't have some columns, the values for those columns in uxmpp_locks will be NULL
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

CREATE OR REPLACE VIEW uxmpp.uxmpp_locks AS
SELECT * FROM ux_catalog.uxmpp_locks();

ALTER VIEW uxmpp.uxmpp_locks SET SCHEMA ux_catalog;

GRANT SELECT ON ux_catalog.uxmpp_locks TO PUBLIC;
