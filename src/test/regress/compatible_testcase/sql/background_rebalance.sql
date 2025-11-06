CREATE SCHEMA background_rebalance;
SET search_path TO background_rebalance;
SET uxmpp.next_shard_id TO 85674000;
SET uxmpp.shard_replication_factor TO 1;

ALTER SYSTEM SET uxmpp.background_task_queue_interval TO '1s';
SELECT ux_reload_conf();

CREATE TABLE t1 (a int PRIMARY KEY);
SELECT create_distributed_table('t1', 'A', shard_count => 4, COLOCATE_WITH => 'NONE');

-- verify the rebalance works - no-op - when the shards are balanced. Noop is shown by wait complaining there is nothing
-- to wait on.
SELECT 1 FROM uxmpp_rebalance_start();
SELECT uxmpp_rebalance_wait();

SELECT uxmpp_move_shard_placement(85674000, 'localhost', :WORKER_1_PORT, 'localhost', :WORKER_2_PORT, shard_transfer_mode => 'BLOCK_WRITES');

-- rebalance a table in the background
SELECT 1 FROM uxmpp_rebalance_start();
SELECT uxmpp_rebalance_wait();

SELECT uxmpp_move_shard_placement(85674000, 'localhost', :WORKER_1_PORT, 'localhost', :WORKER_2_PORT, shard_transfer_mode => 'BLOCK_WRITES');

CREATE TABLE t2 (a int);
SELECT create_distributed_table('T2', 'A' , COLOCATE_WITH => 'T1');

-- show that we get an error when a table in the colocation group can't be moved non-blocking
SELECT 1 FROM uxmpp_rebalance_start();
SELECT 1 FROM uxmpp_rebalance_start(shard_transfer_mode => 'BLOCK_WRITES');
SELECT uxmpp_rebalance_wait();

DROP TABLE t2;

SELECT uxmpp_move_shard_placement(85674000, 'localhost', :WORKER_1_PORT, 'localhost', :WORKER_2_PORT, shard_transfer_mode => 'BLOCK_WRITES');

-- show we can stop a rebalance, the stop causes the move to not have happened, eg, our move back below fails.
SELECT 1 FROM uxmpp_rebalance_start();
SELECT uxmpp_rebalance_stop();
-- waiting on this rebalance is racy, as it sometimes sees no rebalance is ongoing while other times it actually sees it ongoing
-- we simply sleep a bit here
SELECT ux_sleep(1);

-- failing move due to a stopped rebalance, first clean orphans to make the error stable
SET client_min_messages TO WARNING;
CALL uxmpp_cleanup_orphaned_resources();
RESET client_min_messages;
SELECT uxmpp_move_shard_placement(85674000, 'localhost', :WORKER_1_PORT, 'localhost', :WORKER_2_PORT, shard_transfer_mode => 'BLOCK_WRITES');


-- show we can't start the rebalancer twice
SELECT 1 FROM uxmpp_rebalance_start();
SELECT 1 FROM uxmpp_rebalance_start();
SELECT uxmpp_rebalance_wait();

-- show that the old rebalancer cannot be started with a background rebalance in progress
SELECT uxmpp_move_shard_placement(85674000, 'localhost', :WORKER_1_PORT, 'localhost', :WORKER_2_PORT, shard_transfer_mode => 'BLOCK_WRITES');
SELECT 1 FROM uxmpp_rebalance_start();
SELECT rebalance_table_shards();
SELECT uxmpp_rebalance_wait();

DROP TABLE t1;

-- make sure a non-super user can stop rebalancing
CREATE USER non_super_user_rebalance WITH LOGIN;
GRANT ALL ON SCHEMA background_rebalance TO non_super_user_rebalance;

SET ROLE non_super_user_rebalance;

CREATE TABLE non_super_user_t1 (a int PRIMARY KEY);
SELECT create_distributed_table('NON_SUPER_USER_T1', 'A', shard_count => 4, colocate_with => 'NONE');
SELECT uxmpp_move_shard_placement(85674008, 'localhost', :WORKER_1_PORT, 'localhost', :WORKER_2_PORT, shard_transfer_mode => 'BLOCK_WRITES');

SELECT 1 FROM uxmpp_rebalance_start();
SELECT uxmpp_rebalance_stop();

RESET ROLE;

CREATE TABLE ref_no_pk(a int);
SELECT create_reference_table('REF_NO_PK');
CREATE TABLE ref_with_pk(a int primary key);
SELECT create_reference_table('REF_WITH_PK');
-- Add coordinator so there's a node which doesn't have the reference tables
SELECT 1 FROM uxmpp_add_node('localhost', :MASTER_PORT, groupId=>0);

-- fails
BEGIN;
SELECT 1 FROM uxmpp_rebalance_start();
ROLLBACK;
-- success
BEGIN;
SELECT 1 FROM uxmpp_rebalance_start(shard_transfer_mode := 'FORCE_LOGICAL');
ROLLBACK;
-- success
BEGIN;
SELECT 1 FROM uxmpp_rebalance_start(shard_transfer_mode := 'BLOCK_WRITES');
ROLLBACK;

-- fails
SELECT 1 FROM uxmpp_rebalance_start();
-- succeeds
SELECT 1 FROM uxmpp_rebalance_start(shard_transfer_mode := 'FORCE_LOGICAL');
-- wait for success

SELECT uxmpp_rebalance_wait();
SELECT state, details from uxmpp_rebalance_status();

-- Remove coordinator again to allow rerunning of this test
SELECT 1 FROM uxmpp_remove_node('localhost', :MASTER_PORT);
SELECT public.wait_until_metadata_sync(30000);

SET client_min_messages TO WARNING;
DROP SCHEMA background_rebalance CASCADE;
DROP USER non_super_user_rebalance;
