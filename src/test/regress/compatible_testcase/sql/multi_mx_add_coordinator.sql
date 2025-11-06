CREATE SCHEMA mx_add_coordinator;
SET search_path TO mx_add_coordinator,public;
SET client_min_messages TO WARNING;

CREATE USER reprefuser WITH LOGIN;
SET uxmpp.enable_alter_role_propagation TO ON;
-- alter role for other than the extension owner works in enterprise, output differs accordingly
ALTER ROLE reprefuser WITH CREATEDB;

-- check connectivity in the cluster
-- verify that we test for 4 node pairs before we add coordinator to metadata
SELECT bool_and(coalesce(result, false)), COUNT(*) FROM uxmpp_check_cluster_node_health();

SELECT 1 FROM master_add_node('localhost', :MASTER_PORT, groupId => 0);

-- verify that we test for 9 node pairs after we add coordinator to metadata
SELECT bool_and(coalesce(result, false)), COUNT(*) FROM uxmpp_check_cluster_node_health();

-- test that we can test for connectivity when connected to worker nodes as well
\c - - - :WORKER_1_PORT
SELECT bool_and(coalesce(result, false)), COUNT(*) FROM uxmpp_check_cluster_node_health();

\c - - - :MASTER_PORT

-- set the configs after reconnecting to coordinator
SET search_path TO mx_add_coordinator,public;
SET uxmpp.shard_replication_factor TO 1;
SET uxmpp.shard_count TO 8;
SET uxmpp.next_shard_id TO 7000000;
SET uxmpp.next_placement_id TO 7000000;
SET client_min_messages TO WARNING;

-- test that metadata is synced to the workers
SELECT 1 FROM uxmpp_activate_node('localhost', :WORKER_1_PORT);
SELECT 1 FROM uxmpp_activate_node('localhost', :WORKER_2_PORT);

SELECT verify_metadata('localhost', :WORKER_1_PORT),
       verify_metadata('localhost', :WORKER_2_PORT);

CREATE TABLE ref(groupid int);
SELECT CREATE_REFERENCE_TABLE('ref');

\c - - - :WORKER_1_PORT
-- alter role from mx worker isn't allowed when alter role propagation is on
SET uxmpp.enable_alter_role_propagation TO ON;
ALTER ROLE reprefuser WITH CREATEROLE;
-- to alter role locally disable alter role propagation first
SET uxmpp.enable_alter_role_propagation TO OFF;
ALTER ROLE reprefuser WITH CREATEROLE;
SELECT rolcreatedb, rolcreaterole FROM ux_roles WHERE rolname = 'REPREFUSER';
RESET uxmpp.enable_alter_role_propagation;

\c - - - :WORKER_2_PORT
-- show that altering role locally on worker doesn't propagated to other worker
SELECT rolcreatedb, rolcreaterole FROM ux_roles WHERE rolname = 'REPREFUSER';

\c - - - :MASTER_PORT
SET search_path TO mx_add_coordinator,public;
-- show that altering role locally on worker doesn't propagated to coordinator
SELECT rolcreatedb, rolcreaterole FROM ux_roles WHERE rolname = 'REPREFUSER';

SET uxmpp.log_local_commands TO ON;
SET client_min_messages TO DEBUG;

-- if the placement policy is not round-robin, SELECTs on the reference
-- tables use local execution
SELECT COUNT(*) FROM ref;
SELECT COUNT(*) FROM ref;

-- test that distributed functions also use local execution
CREATE OR REPLACE FUNCTION my_group_id()
RETURNS void
LANGUAGE pluxsql
SET search_path FROM CURRENT
AS $$
DECLARE
    gid int;
BEGIN
    SELECT groupid INTO gid
    FROM ux_dist_local_group;

    INSERT INTO mx_add_coordinator.ref(groupid) VALUES (gid);
END;
$$;
SELECT CREATE_DISTRIBUTED_FUNCTION('MY_GROUP_ID()', colocate_with := 'ref');
SELECT my_group_id();
SELECT my_group_id();
SELECT DISTINCT(groupid) FROM ref ORDER BY 1;
TRUNCATE TABLE ref;
-- for round-robin policy, always go to workers
SET uxmpp.task_assignment_policy TO "round-robin";
SELECT COUNT(*) FROM ref;
SELECT COUNT(*) FROM ref;
SELECT COUNT(*) FROM ref;

SELECT my_group_id();
SELECT my_group_id();
SELECT my_group_id();
SELECT DISTINCT(groupid) FROM ref ORDER BY 1;
TRUNCATE TABLE ref;

-- modifications always go through local shard as well as remote ones
INSERT INTO ref VALUES (1);

-- get it ready for the next executions
TRUNCATE ref;
ALTER TABLE ref RENAME COLUMN groupid TO a;

-- test that changes from a metadata node is reflected in the coordinator placement
\c - - - :WORKER_1_PORT
SET search_path TO mx_add_coordinator,public;
INSERT INTO ref VALUES (1), (2), (3);
UPDATE ref SET a = a + 1;
DELETE FROM ref WHERE a > 3;

-- Test we allow reference/local joins on mx workers
CREATE TABLE local_table (a int);
INSERT INTO local_table VALUES (2), (4);

SELECT r.a FROM ref r JOIN local_table lt on r.a = lt.a;


\c - - - :MASTER_PORT
SET search_path TO mx_add_coordinator,public;
SELECT STOP_METADATA_SYNC_TO_NODE('localhost', :MASTER_PORT);

SELECT * FROM ref ORDER BY a;

-- Clear ux_dist_transaction before removing the node. This is to keep the output
-- of multi_mx_transaction_recovery consistent.
SELECT RECOVER_PREPARED_TRANSACTIONS();
SELECT COUNT(*) FROM run_command_on_workers('SELECT RECOVER_PREPARED_TRANSACTIONS()');

-- make sure that we can change a column type
-- that appears in foreign key to reference table
SET uxmpp.shard_replication_factor TO 1;
CREATE TABLE local_fkey_table(id int PRIMARY KEY);
CREATE TABLE referece_table(id int PRIMARY KEY);
SELECT CREATE_REFERENCE_TABLE('REFERECE_TABLE');

CREATE TABLE distributed_table(id int PRIMARY KEY, value_1 int);
SELECT CREATE_DISTRIBUTED_TABLE('DISTRIBUTED_TABLE', 'ID');
INSERT INTO local_fkey_table SELECT i FROM generate_Series(0,100)i;
INSERT INTO referece_table SELECT i FROM generate_Series(0,100)i;
INSERT INTO distributed_table SELECT i, i FROM generate_Series(0,100)i;

ALTER TABLE
	distributed_table
ADD CONSTRAINT
	fkey_delete FOREIGN KEY(value_1)
REFERENCES
	referece_table(id) ON DELETE CASCADE;

ALTER TABLE
	referece_table
ADD CONSTRAINT
	fkey_delete_2 FOREIGN KEY(id)
REFERENCES
	local_fkey_table(id);

ALTER TABLE
	local_fkey_table
ADD CONSTRAINT
	fkey_delete_3 FOREIGN KEY(id)
REFERENCES
	referece_table(id);

-- now we've a distributed table which has a foreign key to a reference table
-- note that this only happens in MX
alter table distributed_table ALTER COLUMN value_1 TYPE bigint;
alter table distributed_table ALTER COLUMN value_1 TYPE int;
alter table referece_table ALTER COLUMN id TYPE bigint;
alter table referece_table ALTER COLUMN id TYPE int;
alter table local_fkey_table ALTER COLUMN id TYPE int;

SET uxmpp.force_max_query_parallelization TO ON;
alter table distributed_table ALTER COLUMN value_1 TYPE bigint;
alter table distributed_table ALTER COLUMN value_1 TYPE int;

SET client_min_messages TO ERROR;
DROP TABLE distributed_table, referece_table, local_fkey_table;
SELECT MASTER_REMOVE_NODE('localhost', :MASTER_PORT);

-- test that metadata is synced to the workers
SELECT 1 FROM uxmpp_activate_node('localhost', :WORKER_1_PORT);
SELECT 1 FROM uxmpp_activate_node('localhost', :WORKER_2_PORT);

SELECT verify_metadata('localhost', :WORKER_1_PORT),
       verify_metadata('localhost', :WORKER_2_PORT);

SET client_min_messages TO error;
DROP SCHEMA mx_add_coordinator CASCADE;
SET search_path TO DEFAULT;
RESET client_min_messages;
