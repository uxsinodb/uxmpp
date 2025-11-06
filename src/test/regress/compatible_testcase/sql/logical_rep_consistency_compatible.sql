CREATE SCHEMA logical_rep_consistency;
SET search_path TO logical_rep_consistency;
SET uxmpp.next_shard_id TO 1990000;

SET uxmpp.shard_count TO 2;
SET uxmpp.shard_replication_factor TO 1;

-- make sure that we are on the default state
SELECT run_command_on_workers($$alter system SET uxmpp.show_shards_for_app_name_prefixes TO '';$$);
SELECT run_command_on_workers($$SELECT ux_reload_conf();$$);

CREATE TABLE test(a int primary key);
SELECT create_distributed_table('test', 'A', colocate_with:='none');

INSERT INTO test SELECT i FROM generate_Series(0,100)i;
SELECT count(*) FROM test;

-- use both APIs and shard_transfer_modes
SELECT uxmpp_move_shard_placement(1990000, 'localhost', :WORKER_1_PORT, 'localhost', :WORKER_2_PORT, shard_transfer_mode:='FORCE_LOGICAL');
SELECT rebalance_table_shards('test', shard_transfer_mode:='FORCE_LOGICAL');
SELECT uxmpp_move_shard_placement(1990000, 'localhost', :WORKER_1_PORT, 'localhost', :WORKER_2_PORT, shard_transfer_mode:='BLOCK_WRITES');

SELECT count(*) FROM test;

SET client_min_messages TO ERROR;
DROP SCHEMA logical_rep_consistency CASCADE;
