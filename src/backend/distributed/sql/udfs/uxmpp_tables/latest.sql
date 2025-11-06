DO LANGUAGE PLUXSQL $$
declare
uxmpp_tables_create_query text;
BEGIN
uxmpp_tables_create_query=$CTCQ$
    CREATE OR REPLACE VIEW %I.uxmpp_tables AS
    SELECT
        logicalrelid AS table_name,
        CASE WHEN partkey IS NOT NULL THEN 'distributed' ELSE
            CASE when repmodel = 't' THEN 'reference' ELSE 'local' END
        END AS uxmpp_table_type,
        coalesce(column_to_column_name(logicalrelid, partkey), '<none>') AS distribution_column,
        colocationid AS colocation_id,
        ux_size_pretty(uxmpp_total_relation_size(logicalrelid, fail_on_error := false)) AS table_size,
        (select count(*) from ux_dist_shard where logicalrelid = p.logicalrelid) AS shard_count,
        ux_get_userbyid(relowner) AS table_owner,
        amname AS access_method
    FROM
        ux_dist_partition p
    JOIN
        ux_class c ON (p.logicalrelid = c.oid)
    LEFT JOIN
        ux_am a ON (a.oid = c.relam)
    WHERE
        -- filter out tables owned by extensions
        logicalrelid NOT IN (
            SELECT
                objid
            FROM
                ux_depend
            WHERE
                classid = 'ux_class'::regclass AND refclassid = 'ux_extension'::regclass AND deptype = 'e'
        )
    ORDER BY
        logicalrelid::text;
$CTCQ$;

IF EXISTS (SELECT 1 FROM ux_namespace WHERE nspname = 'public') THEN
    EXECUTE ux_format(uxmpp_tables_create_query, 'public');
    GRANT SELECT ON public.uxmpp_tables TO public;
ELSE
    EXECUTE ux_format(uxmpp_tables_create_query, 'uxmpp');
    ALTER VIEW uxmpp.uxmpp_tables SET SCHEMA ux_catalog;
    GRANT SELECT ON ux_catalog.uxmpp_tables TO public;
END IF;

END;
$$;
