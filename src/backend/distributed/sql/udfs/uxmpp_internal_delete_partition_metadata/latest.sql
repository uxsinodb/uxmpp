CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_internal_delete_partition_metadata(table_name regclass)
    RETURNS void
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME';
COMMENT ON FUNCTION ux_catalog.uxmpp_internal_delete_partition_metadata(regclass) IS
    'Deletes a row from ux_dist_partition with table ownership checks';

