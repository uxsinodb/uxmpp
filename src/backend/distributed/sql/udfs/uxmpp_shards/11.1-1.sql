CREATE OR REPLACE VIEW ux_catalog.uxmpp_shards AS
SELECT
     ux_dist_shard.logicalrelid AS table_name,
     ux_dist_shard.shardid,
     shard_name(ux_dist_shard.logicalrelid, ux_dist_shard.shardid) as shard_name,
     CASE WHEN partkey IS NOT NULL THEN 'distributed' WHEN repmodel = 't' THEN 'reference' ELSE 'local' END AS uxmpp_table_type,
     colocationid AS colocation_id,
     ux_dist_node.nodename,
     ux_dist_node.nodeport,
     size as shard_size
FROM
   ux_dist_shard
JOIN
   ux_dist_placement
ON
   ux_dist_shard.shardid = ux_dist_placement.shardid
JOIN
   ux_dist_node
ON
   ux_dist_placement.groupid = ux_dist_node.groupid
JOIN
   ux_dist_partition
ON
   ux_dist_partition.logicalrelid = ux_dist_shard.logicalrelid
LEFT JOIN
   (SELECT (regexp_matches(table_name,'_(\d+)$'))[1]::int as shard_id, max(size) as size from uxmpp_shard_sizes() GROUP BY shard_id) as shard_sizes
ON
    ux_dist_shard.shardid = shard_sizes.shard_id
WHERE
   ux_dist_placement.shardstate = 1
AND
   -- filter out tables owned by extensions
   ux_dist_partition.logicalrelid NOT IN (
      SELECT
         objid
      FROM
         ux_depend
      WHERE
         classid = 'ux_class'::regclass AND refclassid = 'ux_extension'::regclass AND deptype = 'e'
   )
ORDER BY
   ux_dist_shard.logicalrelid::text, shardid
;

GRANT SELECT ON ux_catalog.uxmpp_shards TO public;
