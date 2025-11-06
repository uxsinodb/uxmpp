-- Tests for running transaction recovery from a worker node

SET uxmpp.shard_count TO 4;
SET uxmpp.shard_replication_factor TO 1;

CREATE TABLE test_recovery (x text);
SELECT create_distributed_table('test_recovery', 'x');

\c - - - :worker_1_port

-- Disable auto-recovery for the initial tests
ALTER SYSTEM SET uxmpp.recover_2pc_interval TO -1;
SELECT ux_reload_conf();

-- Ensure ux_dist_transaction is empty for test
SELECT recover_prepared_transactions();
SELECT count(*) FROM ux_dist_transaction;

-- If the groupid of the worker changes this query will produce a
-- different result and the prepared statement names should be adapted
-- accordingly.
SELECT * FROM ux_dist_local_group;

BEGIN;
CREATE TABLE table_should_abort (value int);
PREPARE TRANSACTION 'uxmpp_14_should_abort';

BEGIN;
CREATE TABLE table_should_commit (value int);
PREPARE TRANSACTION 'uxmpp_14_should_commit';

BEGIN;
CREATE TABLE should_be_sorted_into_middle (value int);
PREPARE TRANSACTION 'uxmpp_14_should_be_sorted_into_middle';

-- this node (e.g., node id 14) should not touch
-- transactions with different nodeIds in the gid
BEGIN;
CREATE TABLE table_should_do_nothing (value int);
PREPARE TRANSACTION 'uxmpp_122_should_do_nothing';

-- Add "fake" ux_dist_transaction records and run recovery
INSERT INTO ux_dist_transaction VALUES (14, 'uxmpp_14_should_commit');
INSERT INTO ux_dist_transaction VALUES (14, 'uxmpp_14_should_be_forgotten');
INSERT INTO ux_dist_transaction VALUES (122, 'uxmpp_122_should_do_nothing');

SELECT recover_prepared_transactions();

-- delete the uxmpp_122_should_do_nothing transaction
DELETE FROM ux_dist_transaction WHERE gid = 'uxmpp_122_should_do_nothing' RETURNING *;
ROLLBACK PREPARED 'uxmpp_122_should_do_nothing';

SELECT count(*) FROM ux_dist_transaction;

SELECT count(*) FROM ux_tables WHERE tablename = 'table_should_abort';
SELECT count(*) FROM ux_tables WHERE tablename = 'table_should_commit';

-- plain INSERT does not use 2PC
INSERT INTO test_recovery VALUES ('hello');
SELECT count(*) FROM ux_dist_transaction;

-- Multi-statement transactions should write 2 transaction recovery records
BEGIN;
SET LOCAL uxmpp.enable_local_execution TO false;
INSERT INTO test_recovery VALUES ('hello');
INSERT INTO test_recovery VALUES ('world');
COMMIT;
SELECT count(*) FROM ux_dist_transaction;
SELECT recover_prepared_transactions();

-- the same transaction block, but this time
-- enable local execution as well. The first
-- command is locally executed, the second
-- is remote, so 1 entry is expected
BEGIN;
INSERT INTO test_recovery VALUES ('hello');
INSERT INTO test_recovery VALUES ('world');
COMMIT;
SELECT count(*) FROM ux_dist_transaction;
SELECT recover_prepared_transactions();

-- Committed INSERT..SELECT via coordinator should write 4 transaction recovery records
INSERT INTO test_recovery (x) SELECT 'hello-'||s FROM generate_series(1,100) s;
SELECT count(*) FROM ux_dist_transaction;
SELECT recover_prepared_transactions();

-- Committed COPY should write 3 transaction records (2 fall into the same shard)
COPY test_recovery (x) FROM STDIN CSV;
hello-0
hello-1
world-0
world-1
\.

SELECT count(*) FROM ux_dist_transaction;

-- Test whether auto-recovery runs
ALTER SYSTEM SET uxmpp.recover_2pc_interval TO 10;
SELECT ux_reload_conf();
-- Sleep 1 second to give Valgrind enough time to clear transactions
SELECT ux_sleep(1);
SELECT count(*) FROM ux_dist_transaction;
ALTER SYSTEM RESET uxmpp.recover_2pc_interval;
SELECT ux_reload_conf();

DROP TABLE table_should_commit;

\c - - - :master_port

DROP TABLE test_recovery_ref;
DROP TABLE test_recovery;
