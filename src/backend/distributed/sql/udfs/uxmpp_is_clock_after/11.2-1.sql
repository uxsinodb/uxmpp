CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_is_clock_after(clock_one ux_catalog.cluster_clock, clock_two ux_catalog.cluster_clock)
    RETURNS BOOL
    LANGUAGE C STABLE PARALLEL SAFE STRICT
    AS 'MODULE_PATHNAME',$$uxmpp_is_clock_after$$;

COMMENT ON FUNCTION ux_catalog.uxmpp_is_clock_after(ux_catalog.cluster_clock, ux_catalog.cluster_clock)
    IS 'Accepts logical clock timestamps of two causally related events and returns true if the argument1 happened before argument2';

