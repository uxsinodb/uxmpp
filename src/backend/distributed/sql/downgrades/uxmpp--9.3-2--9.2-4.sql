-- uxmpp--9.3-2--9.2-4
-- this is a downgrade path that will revert the changes made in uxmpp--9.2-4--9.3-2.sql
--
-- 9.3-2 added uxmpp extension owner as a distributed object, if not already in there.
-- However we can not really know if it was a distributed owner prior to 9.3-2.
-- That's why we leave the record in place.

-- Revert the return type to void
DROP FUNCTION ux_catalog.uxmpp_extradata_container(INTERNAL);
CREATE FUNCTION ux_catalog.uxmpp_extradata_container(INTERNAL)
    RETURNS void
    LANGUAGE C
    AS 'MODULE_PATHNAME', $$uxmpp_extradata_container$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_extradata_container(INTERNAL)
    IS 'placeholder function to store additional data in uxdb node trees';

-- Remove newly introduced functions that are absent in earlier versions
DROP FUNCTION ux_catalog.update_distributed_table_colocation(regclass, text);
DROP FUNCTION ux_catalog.replicate_reference_tables();
DROP FUNCTION ux_catalog.uxmpp_remote_connection_stats(
    OUT hostname text,
    OUT port int,
    OUT database_name text,
    OUT connection_count_to_node int);
DROP FUNCTION ux_catalog.worker_create_or_alter_role(
    role_name text,
    create_role_utility_query text,
    alter_role_utility_query text);
DROP FUNCTION ux_catalog.truncate_local_data_after_distributing_table(
    function_name regclass);
