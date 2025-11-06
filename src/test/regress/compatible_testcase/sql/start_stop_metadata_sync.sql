CREATE SCHEMA START_STOP_METADATA_SYNC;
SET search_path TO "START_STOP_METADATA_SYNC";
SET uxmpp.next_shard_id TO 980000;
ALTER SEQUENCE ux_catalog.ux_dist_colocationid_seq RESTART 980000;
SET client_min_messages TO WARNING;
SET uxmpp.shard_count TO 4;
SET uxmpp.shard_replication_factor TO 1;
set time zone 'America/Los_Angeles';
-- create a custom type for testing with a distributed table
CREATE TYPE tt2 AS ENUM ('a', 'b');

-- create test tables
CREATE TABLE DISTRIBUTED_TABLE_1(col int unique, b tt2);
CREATE TABLE "DISTRIBUTED_TABLE_2'! ?._"(col int unique);
CREATE TABLE DISTRIBUTED_TABLE_3(col int);
CREATE TABLE DISTRIBUTED_TABLE_4(a int UNIQUE NOT NULL, b int, c int);
CREATE TABLE REFERENCE_TABLE_1(col int unique);
CREATE TABLE REFERENCE_TABLE_2(col int unique);
CREATE TABLE local_table(col int unique);

-- create a fkey graph: dist -> dist -> ref1 <- local  && ref1 -> ref2
ALTER TABLE DISTRIBUTED_TABLE_1 ADD CONSTRAINT fkey_1 FOREIGN KEY (col) REFERENCES "DISTRIBUTED_TABLE_2'! ?._"(col);
ALTER TABLE "DISTRIBUTED_TABLE_2'! ?._" ADD CONSTRAINT fkey_1 FOREIGN KEY (col) REFERENCES REFERENCE_TABLE_1(col);
ALTER TABLE REFERENCE_TABLE_1 ADD CONSTRAINT fkey_1 FOREIGN KEY (col) REFERENCES REFERENCE_TABLE_2(col);
ALTER TABLE local_table ADD CONSTRAINT fkey_1 FOREIGN KEY (col) REFERENCES REFERENCE_TABLE_1(col);

SELECT CREATE_REFERENCE_TABLE('REFERENCE_TABLE_2');
SELECT CREATE_REFERENCE_TABLE('REFERENCE_TABLE_1');
SELECT CREATE_DISTRIBUTED_TABLE('"DISTRIBUTED_TABLE_2''! ?._"', 'COL');
SELECT CREATE_DISTRIBUTED_TABLE('DISTRIBUTED_TABLE_1', 'COL');
SELECT CREATE_DISTRIBUTED_TABLE('DISTRIBUTED_TABLE_3', 'COL');
SELECT CREATE_DISTRIBUTED_TABLE('DISTRIBUTED_TABLE_4', 'A');

CREATE INDEX ind1 ON DISTRIBUTED_TABLE_4(a);
CREATE INDEX ind2 ON DISTRIBUTED_TABLE_4(b);
CREATE INDEX ind3 ON DISTRIBUTED_TABLE_4(a, b);

CREATE STATISTICS stat ON a,b FROM DISTRIBUTED_TABLE_4;

-- create views to make sure that they'll continue working after stop_sync
INSERT INTO DISTRIBUTED_TABLE_3 VALUES (1);
CREATE VIEW test_view AS SELECT COUNT(*) FROM DISTRIBUTED_TABLE_3;
CREATE MATERIALIZED VIEW test_matview AS SELECT COUNT(*) FROM DISTRIBUTED_TABLE_3;

ALTER TABLE DISTRIBUTED_TABLE_4 DROP COLUMN c;

-- test for hybrid partitioned table (columnar+heap)
CREATE TABLE events(ts timestamptz, i int, n numeric, s text)
  PARTITION BY RANGE (ts);

CREATE TABLE events_2021_jan PARTITION OF events
  FOR VALUES FROM ('2021-01-01') TO ('2021-02-01');

CREATE TABLE events_2021_feb PARTITION OF events
  FOR VALUES FROM ('2021-02-01') TO ('2021-03-01');

INSERT INTO events SELECT
    '2021-01-01'::timestamptz + '0.45 seconds'::interval * g,
    g,
    g*pi(),
    'number: ' || g::text
    FROM generate_series(1,1000) g;

VACUUM (FREEZE, ANALYZE) events_2021_feb;

SELECT CREATE_DISTRIBUTED_TABLE('EVENTS', 'TS');

SELECT ALTER_TABLE_SET_ACCESS_METHOD('EVENTS_2021_JAN', 'COLUMNAR');

VACUUM (FREEZE, ANALYZE) events_2021_jan;

-- add some replicated tables
SET uxmpp.shard_replication_factor TO 2;

-- test for hybrid partitioned table (columnar+heap)
CREATE TABLE events_replicated(ts timestamptz, i int, n numeric, s text)
  PARTITION BY RANGE (ts);

CREATE TABLE events_replicated_2021_jan PARTITION OF events_replicated
  FOR VALUES FROM ('2021-01-01') TO ('2021-02-01');

CREATE TABLE events_replicated_2021_feb PARTITION OF events_replicated
  FOR VALUES FROM ('2021-02-01') TO ('2021-03-01');

INSERT INTO events_replicated SELECT
    '2021-01-01'::timestamptz + '0.45 seconds'::interval * g,
    g,
    g*pi(),
    'number: ' || g::text
    FROM generate_series(1,1000) g;

VACUUM (FREEZE, ANALYZE) events_2021_feb;

SELECT CREATE_DISTRIBUTED_TABLE('EVENTS_REPLICATED', 'TS');
SELECT ALTER_TABLE_SET_ACCESS_METHOD('EVENTS_REPLICATED_2021_JAN', 'COLUMNAR');

CREATE TABLE DISTRIBUTED_TABLE_replicated_1(col int unique, b tt2);
SELECT CREATE_DISTRIBUTED_TABLE('DISTRIBUTED_TABLE_REPLICATED_1', 'COL');
CREATE INDEX indrep1 ON DISTRIBUTED_TABLE_replicated_1(b);

-- sync metadata
SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);

\c - - - :WORKER_1_PORT
SET search_path TO "START_STOP_METADATA_SYNC";
SELECT * FROM DISTRIBUTED_TABLE_1;
CREATE MATERIALIZED VIEW test_matview AS SELECT COUNT(*) FROM DISTRIBUTED_TABLE_3;
SELECT * FROM test_view;
SELECT * FROM test_matview;
SELECT * FROM ux_dist_partition WHERE logicalrelid::text LIKE 'EVENTS%' ORDER BY logicalrelid::text;
SELECT COUNT(*) > 0 FROM ux_dist_node;
SELECT COUNT(*) > 0 FROM ux_dist_shard;
SELECT COUNT(*) > 0 FROM ux_class WHERE relname LIKE 'DISTRIBUTED_TABLE__' AND relnamespace IN (SELECT oid FROM ux_namespace WHERE nspname = 'START_STOP_METADATA_SYNC');
SELECT COUNT(*) > 0 FROM ux_class WHERE relname LIKE 'REFERENCE_TABLE__' AND relnamespace IN (SELECT oid FROM ux_namespace WHERE nspname = 'START_STOP_METADATA_SYNC');
\c - - - :MASTER_PORT
SET search_path TO "START_STOP_METADATA_SYNC";
SELECT * FROM DISTRIBUTED_TABLE_1;
ALTER TABLE DISTRIBUTED_TABLE_4 DROP COLUMN b;

BEGIN;
	SELECT STOP_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
COMMIT;

SELECT * FROM test_view;
SELECT * FROM test_matview;
SELECT COUNT(*) > 0 FROM ux_dist_node;
SELECT COUNT(*) > 0 FROM ux_dist_shard;
SELECT COUNT(*) > 0 FROM ux_class WHERE relname LIKE 'DISTRIBUTED_TABLE__' AND relnamespace IN (SELECT oid FROM ux_namespace WHERE nspname = 'START_STOP_METADATA_SYNC');
SELECT COUNT(*) > 0 FROM ux_class WHERE relname LIKE 'REFERENCE_TABLE__' AND relnamespace IN (SELECT oid FROM ux_namespace WHERE nspname = 'START_STOP_METADATA_SYNC');
\c - - - :WORKER_1_PORT
SET search_path TO "START_STOP_METADATA_SYNC";

SELECT COUNT(*) > 0 FROM ux_dist_node;

\c - - - :MASTER_PORT
SET search_path TO "START_STOP_METADATA_SYNC";
SELECT * FROM DISTRIBUTED_TABLE_1;
BEGIN;
	SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
COMMIT;

\c - - - :WORKER_1_PORT
SELECT COUNT(*) > 0 FROM ux_dist_node;

\c - - - :MASTER_PORT
-- test synchronization for ux_dist_node flags
SELECT UXMPP_SET_NODE_PROPERTY('localhost', :WORKER_2_PORT, 'shouldhaveshards', false);
SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_2_PORT);
SELECT UXMPP_SET_NODE_PROPERTY('localhost', :WORKER_1_PORT, 'shouldhaveshards', false);

\c - - - :WORKER_1_PORT
SELECT hasmetadata, metadatasynced, shouldhaveshards FROM ux_dist_node WHERE nodeport IN (:WORKER_1_PORT, :WORKER_2_PORT) ORDER BY nodeport;

\c - - - :WORKER_2_PORT
SELECT hasmetadata, metadatasynced, shouldhaveshards FROM ux_dist_node WHERE nodeport IN (:WORKER_1_PORT, :WORKER_2_PORT) ORDER BY nodeport;

\c - - - :MASTER_PORT
SELECT UXMPP_SET_NODE_PROPERTY('localhost', :WORKER_2_PORT, 'shouldhaveshards', true);
SELECT STOP_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
SELECT UXMPP_SET_NODE_PROPERTY('localhost', :WORKER_1_PORT, 'shouldhaveshards', true);
\c - - - :WORKER_1_PORT
SELECT hasmetadata, metadatasynced, shouldhaveshards FROM ux_dist_node WHERE nodeport IN (:WORKER_1_PORT, :WORKER_2_PORT) ORDER BY nodeport;

\c - - - :WORKER_2_PORT
SELECT hasmetadata, metadatasynced, shouldhaveshards FROM ux_dist_node WHERE nodeport IN (:WORKER_1_PORT, :WORKER_2_PORT) ORDER BY nodeport;

\c - - - :MASTER_PORT
SELECT STOP_METADATA_SYNC_TO_NODE('localhost', :WORKER_2_PORT);

\c - - - :WORKER_1_PORT
SELECT hasmetadata, metadatasynced, shouldhaveshards FROM ux_dist_node WHERE nodeport IN (:WORKER_1_PORT, :WORKER_2_PORT) ORDER BY nodeport;

\c - - - :WORKER_2_PORT
SELECT hasmetadata, metadatasynced, shouldhaveshards FROM ux_dist_node WHERE nodeport IN (:WORKER_1_PORT, :WORKER_2_PORT) ORDER BY nodeport;

\c - - - :MASTER_PORT
SELECT STOP_METADATA_SYNC_TO_NODE('localhost', :WORKER_2_PORT);

SET search_path TO "START_STOP_METADATA_SYNC";

-- both start & stop metadata sync operations can be transactional
BEGIN;
	-- sync the same node multiple times
	SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
	SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);

	-- sync the same node in the same command
	WITH nodes(name, port) AS (VALUES ('localhost', :WORKER_1_PORT,
									   'localhost', :WORKER_1_PORT,
									   'localhost', :WORKER_2_PORT,
									   'localhost', :WORKER_2_PORT))
	SELECT START_METADATA_SYNC_TO_NODE(name,port) FROM nodes;

	-- stop the same node in the same command
	WITH nodes(name, port) AS (VALUES ('localhost', :WORKER_1_PORT,
									   'localhost', :WORKER_1_PORT,
									   'localhost', :WORKER_2_PORT,
									   'localhost', :WORKER_2_PORT))
	SELECT STOP_METADATA_SYNC_TO_NODE(name,port) FROM nodes;
COMMIT;


\c - - - :WORKER_1_PORT
SELECT COUNT(*) > 0 FROM ux_dist_node;

\c - - - :MASTER_PORT
SET search_path TO "START_STOP_METADATA_SYNC";

-- start metadata sync sets the multi-shard modify mode to sequential
BEGIN;
	SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
	show uxmpp.multi_shard_modify_mode;
COMMIT;

-- stop metadata sync sets the multi-shard modify mode to sequential
BEGIN;
	SELECT STOP_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
	show uxmpp.multi_shard_modify_mode;
COMMIT;

-- multi-connection commands are not allowed with start_metadata_sync
BEGIN;
	SET uxmpp.force_max_query_parallelization TO ON;
	CREATE TABLE test_table(a int);
	SELECT CREATE_DISTRIBUTED_TABLE('TEST_TABLE', 'A');
	SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
ROLLBACK;

-- this is safe because START_METADATA_SYNC_TO_NODE already switches to
-- sequential execution
BEGIN;
	SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
	CREATE TABLE test_table(a int);
	SELECT CREATE_DISTRIBUTED_TABLE('TEST_TABLE', 'A');
ROLLBACK;

-- this is safe because START_METADATA_SYNC_TO_NODE already switches to
-- sequential execution
BEGIN;
	SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
	SET LOCAL uxmpp.shard_replication_factor TO 2;
	CREATE TABLE test_table_rep(a int);
	SELECT CREATE_DISTRIBUTED_TABLE('TEST_TABLE_REP', 'A');
ROLLBACK;

-- multi-shard commands are not allowed with start_metadata_sync
BEGIN;
	-- sync at the start of the tx
	SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
	SET uxmpp.multi_shard_modify_mode TO sequential;
	CREATE TABLE test_table(a int);
	SELECT CREATE_DISTRIBUTED_TABLE('TEST_TABLE', 'A');
	ALTER TABLE test_table ADD COLUMN B INT;
	INSERT INTO test_table SELECT i,i From generate_series(0,100)i;
	SELECT COUNT(*) FROM test_table;
	ALTER TABLE DISTRIBUTED_TABLE_3 ADD COLUMN new_col INT DEFAULT 15;
	SELECT COUNT(*) FROM DISTRIBUTED_TABLE_3;
	-- sync at the end of the tx
	SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
ROLLBACK;

-- multi-shard commands are not allowed with start_metadata_sync
BEGIN;
	-- sync at the start of the tx
	SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
	SET uxmpp.multi_shard_modify_mode TO sequential;
	SET LOCAL uxmpp.shard_replication_factor TO 2;
	CREATE TABLE test_table(a int);
	SELECT CREATE_DISTRIBUTED_TABLE('TEST_TABLE', 'A');
	ALTER TABLE test_table ADD COLUMN B INT;
	INSERT INTO test_table SELECT i,i From generate_series(0,100)i;
	SELECT COUNT(*) FROM test_table;
	ALTER TABLE DISTRIBUTED_TABLE_3 ADD COLUMN new_col INT DEFAULT 15;
	SELECT COUNT(*) FROM DISTRIBUTED_TABLE_3;
	-- sync at the end of the tx
	SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
ROLLBACK;


-- cleanup
\c - - - :MASTER_PORT
SET search_path TO "START_STOP_METADATA_SYNC";

SELECT STOP_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
SELECT STOP_METADATA_SYNC_TO_NODE('localhost', :WORKER_2_PORT);
SET client_min_messages TO WARNING;
DROP SCHEMA START_STOP_METADATA_SYNC CASCADE;
SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_2_PORT);
