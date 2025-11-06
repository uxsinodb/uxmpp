CREATE FUNCTION ux_catalog.uxmpp_shard_sizes(OUT table_name text, OUT size bigint)
  RETURNS SETOF RECORD
  LANGUAGE C STRICT
  AS 'MODULE_PATHNAME', $$uxmpp_shard_sizes$$;
 COMMENT ON FUNCTION ux_catalog.uxmpp_shard_sizes(OUT table_name text, OUT size bigint)
     IS 'returns shards sizes across uxmpp cluster';
