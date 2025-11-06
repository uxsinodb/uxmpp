DROP FUNCTION ux_catalog.replicate_reference_tables;
CREATE FUNCTION ux_catalog.replicate_reference_tables(shard_transfer_mode uxmpp.shard_transfer_mode default 'auto')
  RETURNS VOID
  LANGUAGE C STRICT
  AS 'MODULE_PATHNAME', $$replicate_reference_tables$$;
COMMENT ON FUNCTION ux_catalog.replicate_reference_tables(uxmpp.shard_transfer_mode)
  IS 'replicate reference tables to all nodes';
REVOKE ALL ON FUNCTION ux_catalog.replicate_reference_tables(uxmpp.shard_transfer_mode) FROM PUBLIC;
