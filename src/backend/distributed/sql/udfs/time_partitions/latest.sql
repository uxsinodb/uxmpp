CREATE VIEW uxmpp.time_partitions AS
SELECT partrelid AS parent_table, attname AS partition_column, relid AS partition, lower_bound AS from_value, upper_bound AS to_value, amname AS access_method
FROM (
  SELECT partrelid::regclass AS partrelid, attname, c.oid::regclass AS relid, lower_bound, upper_bound, amname
  FROM ux_class c
  JOIN ux_inherits i ON (c.oid = inhrelid)
  JOIN ux_partitioned_table p ON (inhparent = partrelid)
  JOIN ux_attribute a ON (partrelid = attrelid)
  JOIN ux_type t ON (atttypid = t.oid)
  JOIN ux_namespace tn ON (t.typnamespace = tn.oid)
  LEFT JOIN ux_am am ON (c.relam = am.oid),
  ux_catalog.time_partition_range(c.oid)
  WHERE c.relpartbound IS NOT NULL AND p.partstrat = 'r' AND p.partnatts = 1
  AND a.attnum = ANY(partattrs::int2[])
) partitions
ORDER BY partrelid::text, lower_bound;

ALTER VIEW uxmpp.time_partitions SET SCHEMA ux_catalog;
GRANT SELECT ON ux_catalog.time_partitions TO public;
