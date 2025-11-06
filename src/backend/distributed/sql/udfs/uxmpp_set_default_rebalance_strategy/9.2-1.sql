CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_set_default_rebalance_strategy(
    name text
)
    RETURNS VOID
    STRICT
AS $$
  BEGIN
    LOCK TABLE ux_dist_rebalance_strategy IN SHARE ROW EXCLUSIVE MODE;
    IF NOT EXISTS (SELECT 1 FROM ux_dist_rebalance_strategy t WHERE t.name = $1) THEN
      RAISE EXCEPTION 'strategy with specified name does not exist';
    END IF;
    UPDATE ux_dist_rebalance_strategy SET default_strategy = false WHERE default_strategy = true;
    UPDATE ux_dist_rebalance_strategy t SET default_strategy = true WHERE t.name = $1;
  END;
$$ LANGUAGE pluxsql;

COMMENT ON FUNCTION ux_catalog.uxmpp_set_default_rebalance_strategy(text)
  IS 'changes the default rebalance strategy to the one with the specified name';
