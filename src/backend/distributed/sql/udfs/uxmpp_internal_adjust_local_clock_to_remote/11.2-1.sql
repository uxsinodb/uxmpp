CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_internal_adjust_local_clock_to_remote(ux_catalog.cluster_clock)
    RETURNS void
    LANGUAGE C STABLE PARALLEL SAFE STRICT
    AS 'MODULE_PATHNAME', $$uxmpp_internal_adjust_local_clock_to_remote$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_internal_adjust_local_clock_to_remote(ux_catalog.cluster_clock)
    IS 'Internal UDF used to adjust the local clock to the maximum of nodes in the cluster';

REVOKE ALL ON FUNCTION ux_catalog.uxmpp_internal_adjust_local_clock_to_remote(ux_catalog.cluster_clock) FROM PUBLIC;
