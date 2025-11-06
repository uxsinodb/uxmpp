SET uxmpp.shard_replication_factor to 1;
SET uxmpp.next_shard_id TO 60000;
SET uxmpp.next_placement_id TO 60000;
SET uxmpp.shard_count TO 4;

create schema test_tableam;
set search_path to test_tableam;

SELECT public.run_command_on_coordinator_and_workers($Q$
	SET uxmpp.enable_ddl_propagation TO off;
	CREATE FUNCTION fake_am_handler(internal)
	RETURNS table_am_handler
	AS 'UXMPP'
	LANGUAGE C;
	CREATE ACCESS METHOD fake_am TYPE TABLE HANDLER fake_am_handler;
$Q$);

-- Since UXmpp assumes access methods are part of the extension, make fake_am
-- owned manually to be able to pass checks on UXmpp while distributing tables.
ALTER EXTENSION uxmpp ADD ACCESS METHOD fake_am;

--
-- Hash distributed table using a non-default table access method
--

create table test_hash_dist(id int, val int) using fake_am;
insert into test_hash_dist values (1, 1);

select create_distributed_table('TEST_HASH_DIST','ID', COLOCATE_WITH := 'NONE');

select * from test_hash_dist;
insert into test_hash_dist values (1, 1);

-- we should error on following, since this AM is append only
SET client_min_messages TO ERROR;
delete from test_hash_dist where id=1;
update test_hash_dist set val=2 where id=2;
RESET client_min_messages;

-- ddl events should include "USING fake_am"
SELECT * FROM master_get_table_ddl_events('TEST_HASH_DIST');

--
-- Reference table using a non-default table access method
--

create table test_ref(a int) using fake_am;
insert into test_ref values (1);

select create_reference_table('TEST_REF');

select * from test_ref;
insert into test_ref values (1);

-- we should error on following, since this AM is append only
SET client_min_messages TO ERROR;
delete from test_ref;
update test_ref set a=2;
RESET client_min_messages;

-- ddl events should include "USING fake_am"
SELECT * FROM master_get_table_ddl_events('TEST_REF');

--
-- Range partitioned table using a non-default table access method
--

CREATE TABLE test_range_dist(id int, val int) using fake_am;

SELECT create_distributed_table('TEST_RANGE_DIST', 'ID', 'RANGE');

CALL public.create_range_partitioned_shards('TEST_RANGE_DIST', '{"0","25"}','{"24","49"}');

select * from test_range_dist;
insert into test_range_dist values (1, 1);
COPY test_range_dist FROM PROGRAM 'echo 0, 0 && echo 1, -1 && echo 2, 4 && echo 3, 9' WITH CSV;
COPY test_range_dist FROM PROGRAM 'echo 25, 16 && echo 26, 1 && echo 27, 4 && echo 7, 9' WITH CSV;


-- ddl events should include "USING fake_am"
SELECT * FROM master_get_table_ddl_events('TEST_RANGE_DIST');

--
-- Test copy_copy_shard_placement with a fake_am table
--

select a.shardid, a.nodeport
FROM ux_dist_shard b, ux_dist_shard_placement a
WHERE a.shardid=b.shardid AND logicalrelid = 'TEST_HASH_DIST'::regclass::oid
ORDER BY a.shardid, nodeport;

-- Change repmodel to allow copy_copy_shard_placement
UPDATE ux_dist_partition SET repmodel='C' WHERE logicalrelid = 'TEST_HASH_DIST'::regclass;

SELECT uxmpp_copy_shard_placement(
           get_shard_id_for_distribution_column('TEST_HASH_DIST', '1'),
           'localhost', :WORKER_1_PORT,
           'localhost', :WORKER_2_PORT,
		   transfer_mode := 'BLOCK_WRITES');

select a.shardid, a.nodeport
FROM ux_dist_shard b, ux_dist_shard_placement a
WHERE a.shardid=b.shardid AND logicalrelid = 'TEST_HASH_DIST'::regclass::oid
ORDER BY a.shardid, nodeport;

-- verify that data was copied correctly

\c - - - :WORKER_1_PORT
select * from test_tableam.test_hash_dist_60000 ORDER BY id;

\c - - - :WORKER_2_PORT
select * from test_tableam.test_hash_dist_60000 ORDER BY id;

\c - - - :MASTER_PORT

set search_path to test_tableam;

--
-- Test that partitioned tables work correctly with a fake_am table
--

-- parent using default am, one of children using fake_am
CREATE TABLE test_partitioned(id int, p int, val int)
PARTITION BY RANGE (p);

CREATE TABLE test_partitioned_p1 PARTITION OF test_partitioned
	FOR VALUES FROM (1) TO (10);
CREATE TABLE test_partitioned_p2 PARTITION OF test_partitioned
	FOR VALUES FROM (11) TO (20) USING fake_am;

INSERT INTO test_partitioned VALUES (1, 5, -1), (2, 15, -2);

SELECT create_distributed_table('TEST_PARTITIONED', 'ID');

INSERT INTO test_partitioned VALUES (3, 6, -6), (4, 16, -4);

SELECT count(*) FROM test_partitioned;

DROP TABLE test_partitioned;

-- Specifying access method in parent is not supported.
-- If the below statement ever succeeds, add more tests for
-- the case where children inherit access method from parent.
CREATE TABLE test_partitioned(id int, p int, val int)
PARTITION BY RANGE (p) USING fake_am;

\set VERBOSITY terse
ALTER EXTENSION uxmpp DROP ACCESS METHOD fake_am;
drop schema test_tableam cascade;
