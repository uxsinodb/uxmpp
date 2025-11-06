CREATE SCHEMA TRUNCATE_FROM_WORKERS;
SET search_path TO 'TRUNCATE_FROM_WORKERS';

SET uxmpp.next_shard_id TO 2380000;
SET uxmpp.next_placement_id TO 2380000;

SET uxmpp.shard_replication_factor TO 1;
SET uxmpp.shard_count TO 6;

CREATE TABLE "REFER'ENCE_TABLE"(id int PRIMARY KEY);
SELECT CREATE_REFERENCE_TABLE('REFER''ENCE_TABLE');

CREATE TABLE on_update_fkey_table(id int PRIMARY KEY, value_1 int);
SELECT CREATE_DISTRIBUTED_TABLE('ON_UPDATE_FKEY_TABLE', 'ID');

ALTER TABLE on_update_fkey_table ADD CONSTRAINT fkey FOREIGN KEY(value_1) REFERENCES "REFER'ENCE_TABLE"(id) ON UPDATE CASCADE;

INSERT INTO "REFER'ENCE_TABLE" SELECT i FROM generate_series(0, 100) i;
INSERT INTO on_update_fkey_table SELECT i, i % 100  FROM generate_series(0, 1000) i;

-- also have one replicated table
SET uxmpp.shard_replication_factor TO 2;
CREATE TABLE replicated_table(id int PRIMARY KEY, value_1 int);
SELECT CREATE_DISTRIBUTED_TABLE('REPLICATED_TABLE', 'ID');
INSERT INTO replicated_table SELECT i, i % 100  FROM generate_series(0, 1000) i;

-- first, make sure that truncate from the coordinator workers as expected
TRUNCATE on_update_fkey_table;
SELECT COUNT(*) FROM on_update_fkey_table;

TRUNCATE replicated_table;
SELECT COUNT(*) FROM replicated_table;
SET uxmpp.task_assignment_policy TO "round-robin";
SELECT COUNT(*) FROM replicated_table;
RESET uxmpp.task_assignment_policy;

-- fill the tables again
INSERT INTO on_update_fkey_table SELECT i, i % 100  FROM generate_series(0, 1000) i;
INSERT INTO replicated_table SELECT i, i % 100  FROM generate_series(0, 1000) i;

-- now, show that TRUNCATE CASCADE works expected from the coordinator
TRUNCATE "REFER'ENCE_TABLE" CASCADE;
SELECT COUNT(*) FROM on_update_fkey_table;
SELECT COUNT(*) FROM "REFER'ENCE_TABLE";

-- load some data for the next tests
INSERT INTO "REFER'ENCE_TABLE" SELECT i FROM generate_series(0, 100) i;
INSERT INTO on_update_fkey_table SELECT i, i % 100  FROM generate_series(0, 1000) i;

-- make sure that DDLs along with TRUNCATE worker fine
BEGIN;
	ALTER TABLE on_update_fkey_table ADD COLUMN x INT;
	TRUNCATE on_update_fkey_table;
	SELECT COUNT(*) FROM on_update_fkey_table;
ROLLBACK;

BEGIN;
	ALTER TABLE replicated_table ADD COLUMN x INT;
	TRUNCATE replicated_table;
	SELECT COUNT(*) FROM replicated_table;
ROLLBACK;


\c - - - :WORKER_1_PORT
SET search_path TO 'TRUNCATE_FROM_WORKERS';

-- make sure that TRUNCATE workes expected from the worker node
TRUNCATE on_update_fkey_table;
SELECT COUNT(*) FROM on_update_fkey_table;

-- make sure that TRUNCATE workes expected from the worker node
TRUNCATE replicated_table;
SELECT COUNT(*) FROM replicated_table;

-- load some data
INSERT INTO on_update_fkey_table SELECT i, i % 100  FROM generate_series(0, 1000) i;
INSERT INTO replicated_table SELECT i, i % 100  FROM generate_series(0, 1000) i;

-- now, show that TRUNCATE CASCADE works expected from the worker
TRUNCATE "REFER'ENCE_TABLE" CASCADE;
SELECT COUNT(*) FROM on_update_fkey_table;
SELECT COUNT(*) FROM "REFER'ENCE_TABLE";

-- test within transaction blocks
BEGIN;
	TRUNCATE on_update_fkey_table;
ROLLBACK;

-- test within transaction blocks
BEGIN;
	TRUNCATE replicated_table;
ROLLBACK;

-- test within transaction blocks
BEGIN;
	TRUNCATE "REFER'ENCE_TABLE" CASCADE;
ROLLBACK;

-- test with sequential mode and CASCADE
BEGIN;
	SET LOCAL uxmpp.multi_shard_modify_mode TO sequential;
	TRUNCATE on_update_fkey_table;
	TRUNCATE "REFER'ENCE_TABLE" CASCADE;
ROLLBACK;


-- test with sequential mode and CASCADE
BEGIN;
	SET LOCAL uxmpp.multi_shard_modify_mode TO sequential;
	TRUNCATE replicated_table CASCADE;
ROLLBACK;

-- fill some data for the next test
\c - - - :MASTER_PORT
SET search_path TO 'TRUNCATE_FROM_WORKERS';
INSERT INTO "REFER'ENCE_TABLE" SELECT i FROM generate_series(0, 100) i;

\c - - - :WORKER_1_PORT
SET search_path TO 'TRUNCATE_FROM_WORKERS';

-- make sure that DMLs-SELECTs works along with TRUNCATE worker fine
BEGIN;
	-- we can enable local execution when truncate can be executed locally.
	SET uxmpp.enable_local_execution = 'off';
	INSERT INTO on_update_fkey_table SELECT i, i % 100  FROM generate_series(0, 1000) i;
	SELECT COUNT(*) FROM on_update_fkey_table;
	TRUNCATE on_update_fkey_table;
	SELECT COUNT(*) FROM on_update_fkey_table;
ROLLBACK;

-- make sure that DMLs-SELECTs works along with TRUNCATE worker fine
TRUNCATE replicated_table;
BEGIN;
	-- we can enable local execution when truncate can be executed locally.
	SET uxmpp.enable_local_execution = 'off';
	INSERT INTO replicated_table SELECT i, i % 100  FROM generate_series(0, 1000) i;
	SELECT COUNT(*) FROM replicated_table;
	TRUNCATE replicated_table;
	SELECT COUNT(*) FROM replicated_table;
ROLLBACK;

RESET client_min_messages;

\c - - - :MASTER_PORT

-- also test the infrastructure that is used for supporting
-- TRUNCATE from worker nodes

-- should pass since we don't check for xact block in LOCK_RELATION_IF_EXISTS
SELECT LOCK_RELATION_IF_EXISTS('TRUNCATE_FROM_WORKERS.ON_UPDATE_FKEY_TABLE', 'ACCESS SHARE');

BEGIN;
	-- should fail since the schema is not provided
	SELECT LOCK_RELATION_IF_EXISTS('on_update_fkey_table', 'ACCESS SHARE');
ROLLBACK;

BEGIN;
	-- should work since the schema is in the search path
	SET search_path TO 'TRUNCATE_FROM_WORKERS';
	SELECT LOCK_RELATION_IF_EXISTS('on_update_fkey_table', 'ACCESS SHARE');
ROLLBACK;


BEGIN;
	-- should work since the schema is in the search path
	SET search_path TO 'TRUNCATE_FROM_WORKERS';
	SELECT LOCK_RELATION_IF_EXISTS('replicated_table', 'ACCESS SHARE');
ROLLBACK;

BEGIN;
	-- should return false since there is no such table
	SELECT LOCK_RELATION_IF_EXISTS('TRUNCATE_FROM_WORKERS.ON_UPDATE_FKEY_TABLEXXX', 'ACCESS SHARE');
ROLLBACK;


BEGIN;
	-- should fail since there is no such lock mode
	SELECT LOCK_RELATION_IF_EXISTS('TRUNCATE_FROM_WORKERS.ON_UPDATE_FKEY_TABLE', 'MY LOCK MODE');
ROLLBACK;

BEGIN;
	-- test all lock levels
	SELECT LOCK_RELATION_IF_EXISTS('TRUNCATE_FROM_WORKERS.ON_UPDATE_FKEY_TABLE', 'ACCESS SHARE');
	SELECT LOCK_RELATION_IF_EXISTS('TRUNCATE_FROM_WORKERS.ON_UPDATE_FKEY_TABLE', 'ROW SHARE');
	SELECT LOCK_RELATION_IF_EXISTS('TRUNCATE_FROM_WORKERS.ON_UPDATE_FKEY_TABLE', 'ROW EXCLUSIVE');
	SELECT LOCK_RELATION_IF_EXISTS('TRUNCATE_FROM_WORKERS.ON_UPDATE_FKEY_TABLE', 'SHARE UPDATE EXCLUSIVE');
	SELECT LOCK_RELATION_IF_EXISTS('TRUNCATE_FROM_WORKERS.ON_UPDATE_FKEY_TABLE', 'SHARE');
	SELECT LOCK_RELATION_IF_EXISTS('TRUNCATE_FROM_WORKERS.ON_UPDATE_FKEY_TABLE', 'SHARE ROW EXCLUSIVE');
	SELECT LOCK_RELATION_IF_EXISTS('TRUNCATE_FROM_WORKERS.ON_UPDATE_FKEY_TABLE', 'SHARE ROW EXCLUSIVE');
	SELECT LOCK_RELATION_IF_EXISTS('TRUNCATE_FROM_WORKERS.ON_UPDATE_FKEY_TABLE', 'EXCLUSIVE');
	SELECT LOCK_RELATION_IF_EXISTS('TRUNCATE_FROM_WORKERS.ON_UPDATE_FKEY_TABLE', 'ACCESS EXCLUSIVE');

	-- see them all
	SELECT relation::regclass, mode FROM ux_locks WHERE pid = ux_backend_pid() AND relation = 'TRUNCATE_FROM_WORKERS.ON_UPDATE_FKEY_TABLE'::regclass ORDER BY 2 DESC;
COMMIT;

DROP SCHEMA TRUNCATE_FROM_WORKERS CASCADE;

SET search_path TO public;
