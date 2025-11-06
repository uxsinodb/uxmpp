CREATE VIEW public.uxmpp_tables AS
SELECT
  logicalrelid AS table_name,
  CASE WHEN partkey IS NOT NULL THEN 'distributed' ELSE 'reference' END AS uxmpp_table_type,
  coalesce(column_to_column_name(logicalrelid, partkey), '<none>') AS distribution_column,
  colocationid AS colocation_id,
  ux_size_pretty(uxmpp_total_relation_size(logicalrelid, fail_on_error := false)) AS table_size,
  (select count(*) from ux_dist_shard where logicalrelid = p.logicalrelid) AS shard_count,
  ux_get_userbyid(relowner) AS table_owner,
  amname AS access_method
FROM
  ux_dist_partition p
JOIN
  ux_class c ON (p.logicalrelid = c.oid)
LEFT JOIN
  ux_am a ON (a.oid = c.relam)
WHERE
  partkey IS NOT NULL OR repmodel = 't'
ORDER BY
  logicalrelid::text;
