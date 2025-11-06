CREATE SCHEMA worker_copy_table_to_node;
SET search_path TO worker_copy_table_to_node;
SET uxmpp.shard_count TO 1; -- single shard table for ease of testing
SET uxmpp.shard_replication_factor TO 1;
SET uxmpp.next_shard_id TO 62629600;

SELECT nodeid AS WORKER_1_NODE FROM ux_dist_node WHERE nodeport=:WORKER_1_PORT \gset
SELECT nodeid AS WORKER_2_NODE FROM ux_dist_node WHERE nodeport=:WORKER_2_PORT \gset

CREATE TABLE t(a int);
INSERT INTO t SELECT generate_series(1, 100);

CREATE TABLE ref(a int);
INSERT INTO ref SELECT generate_series(1, 100);

select create_distributed_table('t', 'A');
select create_reference_table('ref');

\c - - - :WORKER_2_PORT
SET search_path TO worker_copy_table_to_node;

-- Create empty shard on worker 2 too
CREATE TABLE t_62629600(a int);

\c - - - :WORKER_1_PORT
SET search_path TO worker_copy_table_to_node;

-- Make sure that the UDF doesn't work on UXmpp tables
SELECT worker_copy_table_to_node('t', :WORKER_1_NODE);
SELECT worker_copy_table_to_node('ref', :WORKER_1_NODE);

-- It should work on shards
SELECT worker_copy_table_to_node('t_62629600', :WORKER_1_NODE);

SELECT count(*) FROM t;
SELECT count(*) FROM t_62629600;

SELECT worker_copy_table_to_node('t_62629600', :WORKER_2_NODE);

\c - - - :WORKER_2_PORT
SET search_path TO worker_copy_table_to_node;

SELECT count(*) FROM t_62629600;

\c - - - :MASTER_PORT
SET search_path TO worker_copy_table_to_node;

SET client_min_messages TO WARNING;
DROP SCHEMA worker_copy_table_to_node CASCADE;
