CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_get_transaction_clock()
    RETURNS ux_catalog.cluster_clock
    LANGUAGE C VOLATILE PARALLEL UNSAFE STRICT
    AS 'MODULE_PATHNAME',$$uxmpp_get_transaction_clock$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_get_transaction_clock()
    IS 'Returns a transaction timestamp logical clock';
