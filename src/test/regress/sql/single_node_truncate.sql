CREATE SCHEMA single_node_truncate;
SET search_path TO single_node_truncate;
SET uxmpp.shard_replication_factor TO 1;

-- helper view that prints out local table names and sizes in the schema
CREATE VIEW table_sizes AS
SELECT
  c.relname as name,
  ux_catalog.ux_table_size(c.oid) > 0 as has_data
FROM ux_catalog.ux_class c
     LEFT JOIN ux_catalog.ux_namespace n ON n.oid = c.relnamespace
WHERE c.relkind = 'r'
      AND n.nspname = 'single_node_truncate'
ORDER BY 1;


-- test truncating reference tables
CREATE TABLE ref(id int UNIQUE, data int);
INSERT INTO ref SELECT x,x FROM generate_series(1,10000) x;
SELECT create_reference_table('ref');

CREATE TABLE uxmpp_local(id int, ref_id int REFERENCES ref(id));
INSERT INTO uxmpp_local SELECT x,x FROM generate_series(1,10000) x;

-- verify that shell tables for uxmpp local tables are empty
SELECT * FROM table_sizes;

-- verify that this UDF is noop on UXmpp local tables
SELECT truncate_local_data_after_distributing_table('uxmpp_local');
SELECT * FROM table_sizes;

-- test that we allow cascading truncates to uxmpp local tables
BEGIN;
SELECT truncate_local_data_after_distributing_table('ref');
SELECT * FROM table_sizes;
ROLLBACK;

-- test that we allow distributing tables that have foreign keys to reference tables
CREATE TABLE dist(id int, ref_id int REFERENCES ref(id));
INSERT INTO dist SELECT x,x FROM generate_series(1,10000) x;
SELECT create_distributed_table('dist','id');

-- the following should truncate ref, dist and uxmpp_local
BEGIN;
SELECT truncate_local_data_after_distributing_table('ref');
SELECT * FROM table_sizes;
ROLLBACK;

-- the following should truncate dist table only
BEGIN;
SELECT truncate_local_data_after_distributing_table('dist');
SELECT * FROM table_sizes;
ROLLBACK;

DROP TABLE ref, dist, uxmpp_local;
DROP VIEW table_sizes;
DROP SCHEMA single_node_truncate CASCADE;

-- Remove the coordinator
SELECT 1 FROM master_remove_node('localhost', :master_port);
-- restart nodeid sequence so that multi_cluster_management still has the same
-- nodeids
ALTER SEQUENCE ux_dist_node_nodeid_seq RESTART 1;
