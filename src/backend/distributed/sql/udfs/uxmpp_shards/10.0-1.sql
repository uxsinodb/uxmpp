CREATE OR REPLACE VIEW uxmpp.uxmpp_shards AS
WITH shard_sizes AS (SELECT * FROM ux_catalog.uxmpp_shard_sizes())
SELECT
     ux_dist_shard.logicalrelid AS table_name,
     ux_dist_shard.shardid,
     shard_name(ux_dist_shard.logicalrelid, ux_dist_shard.shardid) as shard_name,
     CASE WHEN partkey IS NOT NULL THEN 'distributed' WHEN repmodel = 't' THEN 'reference' ELSE 'local' END AS uxmpp_table_type,
     colocationid AS colocation_id,
     ux_dist_node.nodename,
     ux_dist_node.nodeport,
     (SELECT size FROM shard_sizes WHERE
       shard_name(ux_dist_shard.logicalrelid, ux_dist_shard.shardid) = table_name
       OR
       ux_catalog.concat('public.', shard_name(ux_dist_shard.logicalrelid, ux_dist_shard.shardid)) = table_name
      LIMIT 1) as shard_size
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
ORDER BY
   ux_dist_shard.logicalrelid::text, shardid
;

ALTER VIEW uxmpp.uxmpp_shards SET SCHEMA ux_catalog;
GRANT SELECT ON ux_catalog.uxmpp_shards TO public;
