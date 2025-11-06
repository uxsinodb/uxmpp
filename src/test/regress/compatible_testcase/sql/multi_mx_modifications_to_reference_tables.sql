

SET uxmpp.next_shard_id TO 100400;

-- =================================================================
-- test modification functionality on reference tables from MX nodes
-- =================================================================

CREATE SCHEMA MX_MODIFY_REFERENCE_TABLE;
SET search_path TO 'MX_MODIFY_REFERENCE_TABLE';

SET uxmpp.shard_count TO 4;
SET uxmpp.shard_replication_factor TO 1;

SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_2_PORT);

CREATE TABlE ref_table(id int, value_1 int);
SELECT CREATE_REFERENCE_TABLE('REF_TABLE');

CREATE TABlE ref_table_2(id int, value_1 int);
SELECT CREATE_REFERENCE_TABLE('REF_TABLE_2');

CREATE TABLE test_table_1(id int, value_1 int);
SELECT CREATE_DISTRIBUTED_TABLE('TEST_TABLE_1', 'ID');
INSERT INTO test_table_1 VALUES(5,5),(6,6);

\c - - - :WORKER_1_PORT
SET search_path TO 'MX_MODIFY_REFERENCE_TABLE';

-- Simple DML operations from the first worker node
INSERT INTO ref_table VALUES(1,1),(2,2);
SELECT SUM(value_1) FROM ref_table;

UPDATE ref_table SET value_1 = 1 WHERE id = 2;
SELECT SUM(value_1) FROM ref_table;

DELETE FROM ref_table;
SELECT SUM(value_1) FROM ref_table;

COPY ref_table FROM STDIN DELIMITER ',';
1,1
2,2
\.
SELECT SUM(value_1) FROM ref_table;

-- Select For Update also follows the same logic with modification.
-- It has been started to be supported on MX nodes with DML operations.
SELECT * FROM ref_table FOR UPDATE;

-- Both distributed and non-distributed INSERT INTO ... SELECT
-- queries are also supported on MX nodes.
INSERT INTO ref_table SELECT * FROM test_table_1;
SELECT SUM(value_1) FROM ref_table;

INSERT INTO ref_table_2 SELECT * FROM ref_table;
SELECT SUM(value_1) FROM ref_table_2;

-- Now connect to the second worker and observe the results as well
\c - - - :WORKER_2_PORT
SET search_path TO 'MX_MODIFY_REFERENCE_TABLE';

SELECT SUM(value_1) FROM ref_table;
SELECT SUM(value_1) FROM ref_table_2;

-- Run basic queries from second worker node. These tests have been added
-- since locking logic is slightly different between running these commands
-- from first worker node and the second one
INSERT INTO ref_table VALUES(1,1),(2,2);
SELECT SUM(value_1) FROM ref_table;

UPDATE ref_table SET value_1 = 1 WHERE id = 2;
SELECT SUM(value_1) FROM ref_table;

COPY ref_table FROM STDIN DELIMITER ',';
1,1
2,2
\.
SELECT SUM(value_1) FROM ref_table;

INSERT INTO ref_table SELECT * FROM test_table_1;
SELECT SUM(value_1) FROM ref_table;

INSERT INTO ref_table_2 SELECT * FROM ref_table;
SELECT SUM(value_1) FROM ref_table_2;

\c - - - :MASTER_PORT

SET search_path TO 'public';
DROP SCHEMA MX_MODIFY_REFERENCE_TABLE CASCADE;
