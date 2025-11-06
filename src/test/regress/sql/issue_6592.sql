-- https://github.com/uxmppdata/uxmpp/issues/6592
SET uxmpp.next_shard_id TO 180000;
CREATE TABLE ref_table_to_be_dropped_6592 (key int);
SELECT create_reference_table('ref_table_to_be_dropped_6592');
CREATE TABLE ref_table_oid AS SELECT oid FROM ux_class WHERE relname = 'ref_table_to_be_dropped_6592';
SET uxmpp.enable_ddl_propagation TO OFF;
DROP TABLE ref_table_to_be_dropped_6592 CASCADE; -- uxmpp_drop_all_shards doesn't drop shards and metadata

-- ensure that coordinator is added to ux_dist_node
SET client_min_messages to ERROR;
SELECT 1 FROM master_add_node('localhost', :master_port, groupId => 0);
RESET client_min_messages;

-- error out for the dropped reference table
CREATE TABLE uxmpp_local_table(id int, other_column int);
SELECT uxmpp_add_local_table_to_metadata('uxmpp_local_table');
RESET uxmpp.enable_ddl_propagation;
DROP TABLE uxmpp_local_table;

\c - - - :worker_1_port
SET uxmpp.enable_ddl_propagation TO OFF;
DELETE FROM ux_dist_partition WHERE logicalrelid = 'ref_table_to_be_dropped_6592'::regclass;
DELETE FROM ux_dist_placement WHERE shardid = 180000;
DELETE FROM ux_dist_shard WHERE shardid = 180000;
DROP TABLE IF EXISTS ref_table_to_be_dropped_6592;
DROP TABLE IF EXISTS ref_table_to_be_dropped_6592_180000;
\c - - - :worker_2_port
SET uxmpp.enable_ddl_propagation TO OFF;
DELETE FROM ux_dist_partition WHERE logicalrelid = 'ref_table_to_be_dropped_6592'::regclass;
DELETE FROM ux_dist_placement WHERE shardid = 180000;
DELETE FROM ux_dist_shard WHERE shardid = 180000;
DROP TABLE IF EXISTS ref_table_to_be_dropped_6592;
DROP TABLE IF EXISTS ref_table_to_be_dropped_6592_180000;
\c - - - :master_port
DELETE FROM ux_dist_placement WHERE shardid = 180000;
DELETE FROM ux_dist_shard WHERE shardid = 180000;
DELETE FROM ux_dist_partition WHERE logicalrelid IN (SELECT oid FROM ref_table_oid);
DROP TABLE ref_table_oid;
SELECT 1 FROM uxmpp_remove_node('localhost', :master_port);
