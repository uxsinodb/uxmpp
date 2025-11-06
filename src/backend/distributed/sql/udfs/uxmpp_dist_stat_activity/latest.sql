DROP VIEW IF EXISTS ux_catalog.uxmpp_dist_stat_activity;

CREATE OR REPLACE VIEW uxmpp.uxmpp_dist_stat_activity AS
SELECT * FROM uxmpp_stat_activity
WHERE is_worker_query = false;

ALTER VIEW uxmpp.uxmpp_dist_stat_activity SET SCHEMA ux_catalog;
GRANT SELECT ON ux_catalog.uxmpp_dist_stat_activity TO PUBLIC;
