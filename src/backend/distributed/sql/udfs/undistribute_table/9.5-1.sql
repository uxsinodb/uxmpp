CREATE OR REPLACE FUNCTION ux_catalog.undistribute_table(
    table_name regclass)
    RETURNS VOID
    LANGUAGE C STRICT
AS 'MODULE_PATHNAME', $$undistribute_table$$;

COMMENT ON FUNCTION ux_catalog.undistribute_table(
    table_name regclass)
    IS 'undistributes a distributed table';
