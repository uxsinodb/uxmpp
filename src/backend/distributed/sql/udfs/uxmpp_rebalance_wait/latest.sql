CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_rebalance_wait()
    RETURNS VOID
    AS 'MODULE_PATHNAME'
    LANGUAGE C VOLATILE;
COMMENT ON FUNCTION ux_catalog.uxmpp_rebalance_wait()
    IS 'wait on a running rebalance in the background';
GRANT EXECUTE ON FUNCTION ux_catalog.uxmpp_rebalance_wait() TO PUBLIC;
