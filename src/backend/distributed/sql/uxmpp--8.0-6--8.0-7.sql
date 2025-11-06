--  uxmpp--8.0-6--8.0-7
SET search_path = 'ux_catalog';

CREATE VIEW uxmpp.uxmpp_lock_waits AS

WITH
uxmpp_dist_stat_activity AS
(
  SELECT * FROM uxmpp_dist_stat_activity
),
unique_global_wait_edges AS
(
	SELECT DISTINCT ON(waiting_node_id, waiting_transaction_num, blocking_node_id, blocking_transaction_num) * FROM dump_global_wait_edges()
),
uxmpp_dist_stat_activity_with_node_id AS
(
  SELECT
  uxmpp_dist_stat_activity.*, (CASE uxmpp_dist_stat_activity.master_query_host_name WHEN 'coordinator_host' THEN 0 ELSE ux_dist_node.nodeid END) as initiator_node_id
  FROM
  uxmpp_dist_stat_activity LEFT JOIN ux_dist_node
  ON
  uxmpp_dist_stat_activity.master_query_host_name = ux_dist_node.nodename AND
  uxmpp_dist_stat_activity.master_query_host_port = ux_dist_node.nodeport
)
SELECT
 waiting.pid AS waiting_pid,
 blocking.pid AS blocking_pid,
 waiting.query AS blocked_statement,
 blocking.query AS current_statement_in_blocking_process,
 waiting.initiator_node_id AS waiting_node_id,
 blocking.initiator_node_id AS blocking_node_id,
 waiting.master_query_host_name AS waiting_node_name,
 blocking.master_query_host_name AS blocking_node_name,
 waiting.master_query_host_port AS waiting_node_port,
 blocking.master_query_host_port AS blocking_node_port
FROM
 unique_global_wait_edges
JOIN
 uxmpp_dist_stat_activity_with_node_id waiting ON (unique_global_wait_edges.waiting_transaction_num = waiting.transaction_number AND unique_global_wait_edges.waiting_node_id = waiting.initiator_node_id)
JOIN
 uxmpp_dist_stat_activity_with_node_id blocking ON (unique_global_wait_edges.blocking_transaction_num = blocking.transaction_number AND unique_global_wait_edges.blocking_node_id = blocking.initiator_node_id);

ALTER VIEW uxmpp.uxmpp_lock_waits SET SCHEMA ux_catalog;
GRANT SELECT ON ux_catalog.uxmpp_lock_waits TO PUBLIC;

RESET search_path;
