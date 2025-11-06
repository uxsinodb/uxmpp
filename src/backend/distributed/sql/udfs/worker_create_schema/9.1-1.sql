CREATE FUNCTION ux_catalog.worker_create_schema(bigint)
    RETURNS void
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME', $$worker_create_schema$$;
COMMENT ON FUNCTION ux_catalog.worker_create_schema(bigint)
    IS 'create schema in remote node';

REVOKE ALL ON FUNCTION ux_catalog.worker_create_schema(bigint) FROM PUBLIC;
