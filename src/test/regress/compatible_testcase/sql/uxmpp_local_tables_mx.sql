\set VERBOSITY terse

SET uxmpp.next_shard_id TO 1508000;
SET uxmpp.shard_replication_factor TO 1;
SET uxmpp.enable_local_execution TO ON;
SET uxmpp.log_local_commands TO ON;

CREATE SCHEMA uxmpp_local_tables_mx;
SET search_path TO uxmpp_local_tables_mx;

-- ensure that coordinator is added to ux_dist_node
SET client_min_messages to ERROR;
SELECT 1 FROM master_add_node('localhost', :MASTER_PORT, groupId => 0);
RESET client_min_messages;

--------------
-- triggers --
--------------

CREATE TABLE uxmpp_local_table (value int);
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('UXMPP_LOCAL_TABLE');

-- first stop metadata sync to worker_1
SELECT STOP_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);

CREATE FUNCTION dummy_function() RETURNS trigger AS $dummy_function$
BEGIN
    RAISE EXCEPTION 'a trigger that throws this exception';
END;
$dummy_function$ LANGUAGE pluxsql;

CREATE TRIGGER dummy_function_trigger
BEFORE UPDATE OF value ON uxmpp_local_table
FOR EACH ROW EXECUTE FUNCTION dummy_function();

-- Show that we can activate node successfully. That means, we create
-- the function that trigger needs in mx workers too.
SELECT 1 FROM uxmpp_activate_node('localhost', :WORKER_1_PORT);

-- show that the trigger is not allowed to depend(explicitly) on an extension.
CREATE EXTENSION seg;
ALTER TRIGGER dummy_function_trigger ON uxmpp_local_table DEPENDS ON EXTENSION seg;
ALTER TRIGGER dummy_function_trigger ON uxmpp_local_table RENAME TO renamed_trigger;
ALTER TABLE uxmpp_local_table DISABLE TRIGGER ALL;
-- show that update trigger mx relation is renamed and disabled.
-- both workers should should print 1.
SELECT RUN_COMMAND_ON_WORKERS(
$$
SELECT COUNT(*) FROM ux_trigger
WHERE ux_trigger.tgrelid='UXMPP_LOCAL_TABLES_MX.UXMPP_LOCAL_TABLE'::regclass AND
      ux_trigger.tgname='RENAMED_TRIGGER' AND
      ux_trigger.tgenabled='D'
$$);

CREATE FUNCTION another_dummy_function() RETURNS trigger AS $another_dummy_function$
BEGIN
    RAISE EXCEPTION 'another trigger that throws another exception';
END;
$another_dummy_function$ LANGUAGE pluxsql;
-- Show that we can create the trigger successfully. That means, we create
-- the function that trigger needs in mx worker too when processing CREATE
-- TRIGGER commands.
CREATE TRIGGER another_dummy_function_trigger
AFTER TRUNCATE ON uxmpp_local_table
FOR EACH STATEMENT EXECUTE FUNCTION another_dummy_function();

-- create some test tables before next three sections
-- and define some foreign keys between them

CREATE TABLE uxmpp_local_table_1(l1 int);
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('UXMPP_LOCAL_TABLE_1');
CREATE TABLE reference_table_1(r1 int primary key);
SELECT CREATE_REFERENCE_TABLE('REFERENCE_TABLE_1');

ALTER TABLE uxmpp_local_table_1 ADD CONSTRAINT fkey_local_to_ref FOREIGN KEY(l1) REFERENCES reference_table_1(r1) ON DELETE CASCADE;

CREATE TABLE uxmpp_local_table_2(l1 int primary key);
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('UXMPP_LOCAL_TABLE_2');
CREATE TABLE reference_table_2(r1 int);
SELECT CREATE_REFERENCE_TABLE('REFERENCE_TABLE_2');

ALTER TABLE reference_table_2 ADD CONSTRAINT fkey_ref_to_local FOREIGN KEY(r1) REFERENCES uxmpp_local_table_2(l1) ON DELETE RESTRICT;

CREATE TABLE uxmpp_local_table_3(l1 int);
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('UXMPP_LOCAL_TABLE_3');
CREATE TABLE uxmpp_local_table_4(l1 int primary key);
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('UXMPP_LOCAL_TABLE_4');

ALTER TABLE uxmpp_local_table_3 ADD CONSTRAINT fkey_local_to_local FOREIGN KEY(l1) REFERENCES uxmpp_local_table_4(l1) ON UPDATE SET NULL;

-- check stats creation
CREATE TABLE uxmpp_local_table_stats(a int, b int);
CREATE STATISTICS stx1 ON a, b FROM uxmpp_local_table_stats;
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('UXMPP_LOCAL_TABLE_STATS');
CREATE STATISTICS stx2 ON a, b FROM uxmpp_local_table_stats;
CREATE STATISTICS stx3 ON a, b FROM uxmpp_local_table_stats;
CREATE STATISTICS stx4 ON a, b FROM uxmpp_local_table_stats;
ALTER STATISTICS stx3 RENAME TO stx5;
DROP STATISTICS stx4;

SELECT stxname FROM ux_statistic_ext ORDER BY stxname;

-- and switch to worker1
\c - - - :WORKER_1_PORT
SET search_path TO uxmpp_local_tables_mx;

-----------------------------------------------------------
-- foreign key from uxmpp local table to reference table --
-----------------------------------------------------------

-- show that on delete cascade works
INSERT INTO reference_table_1 VALUES (11);
INSERT INTO uxmpp_local_table_1 VALUES (11);
DELETE FROM reference_table_1 WHERE r1=11;
-- should print 0 rows
SELECT * FROM uxmpp_local_table_1 ORDER BY l1;

-- show that we are checking for foreign key constraint, below should fail
INSERT INTO uxmpp_local_table_1 VALUES (2);

-- below should work
INSERT INTO reference_table_1 VALUES (2);
INSERT INTO uxmpp_local_table_1 VALUES (2);

-----------------------------------------------------------
-- foreign key from reference table to uxmpp local table --
-----------------------------------------------------------

-- show that we are checking for foreign key constraint, below should fail
INSERT INTO reference_table_2 VALUES (4);

-- below should work
INSERT INTO uxmpp_local_table_2 VALUES (4);
INSERT INTO reference_table_2 VALUES (4);

-------------------------------------------------------------
-- foreign key from uxmpp local table to uxmpp local table --
-------------------------------------------------------------

-- show that we are checking for foreign key constraint, below should fail
INSERT INTO uxmpp_local_table_3 VALUES (3);

-- below shoud work
INSERT INTO uxmpp_local_table_4 VALUES (3);
INSERT INTO uxmpp_local_table_3 VALUES (3);

UPDATE uxmpp_local_table_4 SET l1=6 WHERE l1=3;

-- show that it prints only one row with l1=null due to ON UPDATE SET NULL
SELECT * FROM uxmpp_local_table_3;

-- finally show that we do not allow defining foreign key in mx nodes
ALTER TABLE uxmpp_local_table_3 ADD CONSTRAINT fkey_local_to_local_2 FOREIGN KEY(l1) REFERENCES uxmpp_local_table_4(l1);

-- check stats creation
CREATE TABLE uxmpp_local_table_stats2(a int, b int);
CREATE STATISTICS stx8 ON a, b FROM uxmpp_local_table_stats2;
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('UXMPP_LOCAL_TABLE_STATS2');
CREATE STATISTICS stx9 ON a, b FROM uxmpp_local_table_stats2;
DROP STATISTICS stx8;
DROP STATISTICS stx4;

SELECT stxname FROM ux_statistic_ext ORDER BY stxname;

\c - - - :MASTER_PORT
SET search_path TO uxmpp_local_tables_mx;

-- undistribute old tables to prevent unnecessary undistribute logs later
SELECT UNDISTRIBUTE_TABLE('UXMPP_LOCAL_TABLE', cascade_via_foreign_keys=>true);
SELECT UNDISTRIBUTE_TABLE('UXMPP_LOCAL_TABLE_3', cascade_via_foreign_keys=>true);
SELECT UNDISTRIBUTE_TABLE('UXMPP_LOCAL_TABLE_STATS', cascade_via_foreign_keys=>true);

-- verify that mx nodes have the shell table for partitioned uxmpp local tables
CREATE TABLE local_table_fkey(a INT UNIQUE);
CREATE TABLE local_table_fkey2(a INT UNIQUE);
CREATE TABLE partitioned_mx (a INT UNIQUE) PARTITION BY RANGE(a);
ALTER TABLE partitioned_mx ADD CONSTRAINT fkey_to_local FOREIGN KEY (a) REFERENCES local_table_fkey(a);

CREATE TABLE IF NOT EXISTS partitioned_mx_1 PARTITION OF partitioned_mx FOR VALUES FROM (1) TO (4);
CREATE TABLE partitioned_mx_2 (a INT UNIQUE);
ALTER TABLE partitioned_mx ATTACH PARTITION partitioned_mx_2 FOR VALUES FROM (5) TO (8);
SELECT CREATE_REFERENCE_TABLE('local_table_fkey');
CREATE TABLE partitioned_mx_3 (a INT UNIQUE);
ALTER TABLE partitioned_mx ATTACH PARTITION partitioned_mx_3 FOR VALUES FROM (9) TO (12);
-- these should error out since multi-level partitioned uxmpp local tables are not supported
CREATE TABLE IF NOT EXISTS partitioned_mx_4 PARTITION OF partitioned_mx FOR VALUES FROM (13) TO (16) PARTITION BY RANGE (a);
BEGIN;
    CREATE TABLE partitioned_mx_4(a INT UNIQUE) PARTITION BY RANGE (a);
    alter table partitioned_mx attach partition partitioned_mx_4 FOR VALUES FROM (13) TO (16);
END;
CREATE TABLE multi_level_p (a INT UNIQUE) PARTITION BY RANGE (a);
CREATE TABLE IF NOT EXISTS multi_level_c PARTITION OF multi_level_p FOR VALUES FROM (13) TO (16) PARTITION BY RANGE (a);
select UXMPP_ADD_LOCAL_TABLE_TO_METADATA('multi_level_p'); --errors
select UXMPP_ADD_LOCAL_TABLE_TO_METADATA('multi_level_p', true); --errors
-- try attaching a partition with an external foreign key
CREATE TABLE partitioned_mx_4 (a INT UNIQUE);
ALTER TABLE partitioned_mx_4 ADD CONSTRAINT fkey_not_inherited FOREIGN KEY (a) REFERENCES local_table_fkey2(a);
-- these two should error out
ALTER TABLE partitioned_mx ATTACH PARTITION partitioned_mx_4 FOR VALUES FROM (13) TO (16);
ALTER TABLE partitioned_mx ATTACH PARTITION partitioned_mx_4 default;

SELECT
    nmsp_parent.nspname AS parent_schema,
    parent.relname      AS parent,
    nmsp_child.nspname  AS child_schema,
    child.relname       AS child
FROM ux_inherits
    JOIN ux_class parent            ON ux_inherits.inhparent = parent.oid
    JOIN ux_class child             ON ux_inherits.inhrelid   = child.oid
    JOIN ux_namespace nmsp_parent   ON nmsp_parent.oid  = parent.relnamespace
    JOIN ux_namespace nmsp_child    ON nmsp_child.oid   = child.relnamespace
WHERE PARENT.RELNAME='PARTITIONED_MX'
ORDER BY child;

\c - - - :WORKER_1_PORT
SELECT relname FROM ux_class WHERE RELNAME LIKE 'PARTITIONED_MX%' ORDER BY relname;
SELECT
    nmsp_parent.nspname AS parent_schema,
    parent.relname      AS parent,
    nmsp_child.nspname  AS child_schema,
    child.relname       AS child
FROM ux_inherits
    JOIN ux_class parent            ON ux_inherits.inhparent = parent.oid
    JOIN ux_class child             ON ux_inherits.inhrelid   = child.oid
    JOIN ux_namespace nmsp_parent   ON nmsp_parent.oid  = parent.relnamespace
    JOIN ux_namespace nmsp_child    ON nmsp_child.oid   = child.relnamespace
WHERE PARENT.RELNAME='PARTITIONED_MX'
ORDER BY child;

\c - - - :MASTER_PORT
SET search_path TO uxmpp_local_tables_mx;
SET client_min_messages TO ERROR;
DROP TABLE partitioned_mx;
RESET client_min_messages;
-- test cascading via foreign keys
CREATE TABLE cas_1 (a INT UNIQUE);
CREATE TABLE cas_par (a INT UNIQUE) PARTITION BY RANGE(a);
CREATE TABLE cas_par_1 PARTITION OF cas_par FOR VALUES FROM (1) TO (4);
CREATE TABLE cas_par_2 PARTITION OF cas_par FOR VALUES FROM (5) TO (8);
ALTER TABLE cas_par_1 ADD CONSTRAINT fkey_cas_test_1 FOREIGN KEY (a) REFERENCES cas_1(a);
CREATE TABLE cas_par2 (a INT UNIQUE) PARTITION BY RANGE(a);
CREATE TABLE cas_par2_1 PARTITION OF cas_par2 FOR VALUES FROM (1) TO (4);
CREATE TABLE cas_par2_2 PARTITION OF cas_par2 FOR VALUES FROM (5) TO (8);
ALTER TABLE cas_par2_1 ADD CONSTRAINT fkey_cas_test_2 FOREIGN KEY (a) REFERENCES cas_1(a);
CREATE TABLE cas_par3 (a INT UNIQUE) PARTITION BY RANGE(a);
CREATE TABLE cas_par3_1 PARTITION OF cas_par3 FOR VALUES FROM (1) TO (4);
CREATE TABLE cas_par3_2 PARTITION OF cas_par3 FOR VALUES FROM (5) TO (8);
-- these two should error out as we should call the conversion from the parent
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('CAS_PAR2_2');
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('CAS_PAR2_2', cascade_via_foreign_keys=>true);
-- these two should error out as the foreign keys are not inherited from the parent
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('CAS_PAR2');
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('CAS_PAR2', cascade_via_foreign_keys=>true);
-- drop the foreign keys and establish them again using the parent table
ALTER TABLE cas_par_1 DROP CONSTRAINT fkey_cas_test_1;
ALTER TABLE cas_par2_1 DROP CONSTRAINT fkey_cas_test_2;
ALTER TABLE cas_par ADD CONSTRAINT fkey_cas_test_1 FOREIGN KEY (a) REFERENCES cas_1(a);
ALTER TABLE cas_par2 ADD CONSTRAINT fkey_cas_test_2 FOREIGN KEY (a) REFERENCES cas_1(a);
ALTER TABLE cas_par3 ADD CONSTRAINT fkey_cas_test_3 FOREIGN KEY (a) REFERENCES cas_par(a);
-- this should error out as cascade_via_foreign_keys is not set to true
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('CAS_PAR2');
-- this should work
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('CAS_PAR2', cascade_via_foreign_keys=>true);
-- verify the partitioning hierarchy is preserved
select inhrelid::regclass from ux_inherits where inhparent='CAS_PAR'::regclass order by 1;
-- verify the fkeys + fkeys with shard ids are created
select conname from ux_constraint WHERE CONNAME LIKE 'FKEY_CAS_TEST%' order by conname;
-- when all partitions are converted, there should be 40 tables and indexes
-- the individual names are not much relevant, so we only print the COUNT
SELECT COUNT(*) FROM ux_class WHERE RELNAME LIKE 'CAS\_%' AND relnamespace IN
    (SELECT oid FROM ux_namespace WHERE nspname = 'UXMPP_LOCAL_TABLES_MX');
-- verify on the mx worker
\c - - - :WORKER_1_PORT
-- on worker, there should be 20, since the shards are created only on the coordinator
SELECT COUNT(*) FROM ux_class WHERE RELNAME LIKE 'CAS\_%' AND relnamespace IN
    (SELECT oid FROM ux_namespace WHERE nspname = 'UXMPP_LOCAL_TABLES_MX');
-- verify that the shell foreign keys are created on the worker as well
select conname from ux_constraint WHERE CONNAME LIKE 'FKEY_CAS_TEST%' order by conname;
\c - - - :MASTER_PORT
SET search_path TO uxmpp_local_tables_mx;
-- undistribute table
-- this one should error out since we don't set the cascade option as true
SELECT UNDISTRIBUTE_TABLE('CAS_PAR2');
-- this one should work
SET client_min_messages TO WARNING;
SELECT UNDISTRIBUTE_TABLE('CAS_PAR2', cascade_via_foreign_keys=>true);
-- verify the partitioning hierarchy is preserved
select inhrelid::regclass from ux_inherits where inhparent='CAS_PAR'::regclass order by 1;
-- verify that the foreign keys with shard ids are gone, due to undistribution
select conname from ux_constraint WHERE CONNAME LIKE 'FKEY_CAS_TEST%' order by conname;
-- add a non-inherited fkey and verify it fails when trying to convert
ALTER TABLE cas_par2_1 ADD CONSTRAINT fkey_cas_test_3 FOREIGN KEY (a) REFERENCES cas_1(a);
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('CAS_PAR2', cascade_via_foreign_keys=>true);
-- verify UNDISTRIBUTE_TABLE works proper for the mx worker
\c - - - :WORKER_1_PORT
SELECT relname FROM ux_class WHERE RELNAME LIKE 'CAS\_%' ORDER BY relname;
\c - - - :MASTER_PORT
SET search_path TO uxmpp_local_tables_mx;

CREATE TABLE date_partitioned_uxmpp_local_table_seq( measureid bigserial, eventdate date, measure_data jsonb, PRIMARY KEY (measureid, eventdate)) PARTITION BY RANGE(eventdate);
SELECT CREATE_TIME_PARTITIONS('date_partitioned_uxmpp_local_table_seq', INTERVAL '1 month', '2022-01-01', '2021-01-01');
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('date_partitioned_uxmpp_local_table_seq');
DROP TABLE date_partitioned_uxmpp_local_table_seq;
-- test sequences
CREATE TABLE par_uxmpp_local_seq(measureid bigserial, val int) PARTITION BY RANGE(val);
CREATE TABLE par_uxmpp_local_seq_1 PARTITION OF par_uxmpp_local_seq FOR VALUES FROM (1) TO (4);
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('par_uxmpp_local_seq');
INSERT INTO par_uxmpp_local_seq (val) VALUES (1) RETURNING *;
INSERT INTO par_uxmpp_local_seq (val) VALUES (2) RETURNING *;
\c - - - :WORKER_1_PORT
-- insert on the worker
INSERT INTO uxmpp_local_tables_mx.par_uxmpp_local_seq (val) VALUES (1) RETURNING *;
\c - - - :MASTER_PORT
SET search_path TO uxmpp_local_tables_mx;
INSERT INTO par_uxmpp_local_seq (val) VALUES (2) RETURNING *;
SELECT UNDISTRIBUTE_TABLE('par_uxmpp_local_seq');
INSERT INTO par_uxmpp_local_seq (val) VALUES (3) RETURNING *;
SELECT measureid FROM par_uxmpp_local_seq ORDER BY measureid;

-- test adding invalid foreign key to partition table
CREATE TABLE uxmpp_local_parent_1 (a INT UNIQUE) PARTITION BY RANGE(a);
CREATE TABLE uxmpp_local_parent_2 (a INT UNIQUE) PARTITION BY RANGE(a);
CREATE TABLE uxmpp_local_plain (a INT UNIQUE);
CREATE TABLE ref (a INT UNIQUE);
SELECT CREATE_REFERENCE_TABLE('ref');
alter table uxmpp_local_parent_1 add foreign key (a) references uxmpp_local_parent_2(a);
alter table uxmpp_local_plain add foreign key (a) references uxmpp_local_parent_2(a);
CREATE TABLE uxmpp_local_parent_1_child_1 PARTITION OF uxmpp_local_parent_1 FOR VALUES FROM (3) TO (5);
CREATE TABLE uxmpp_local_parent_1_child_2 PARTITION OF uxmpp_local_parent_1 FOR VALUES FROM (30) TO (50);
CREATE TABLE uxmpp_local_parent_2_child_1 PARTITION OF uxmpp_local_parent_2 FOR VALUES FROM (40) TO (60);
-- this one should error out, since we cannot convert it to uxmpp local table,
-- as uxmpp local table partitions cannot have non-inherited foreign keys
alter table uxmpp_local_parent_1_child_1 add foreign key(a) references ref(a);
-- this should work
alter table uxmpp_local_parent_1 add constraint fkey_to_drop_test foreign key(a) references ref(a);
-- this should undistribute the table, and the entries should be gone from ux_dist_partition
select logicalrelid from ux_dist_partition where logicalrelid::text LIKE 'UXMPP_LOCAL_PARENT%' order by logicalrelid;
set client_min_messages to error;
alter table uxmpp_local_parent_1 drop constraint fkey_to_drop_test;
select logicalrelid from ux_dist_partition where logicalrelid::text LIKE 'UXMPP_LOCAL_PARENT%';

-- verify attaching partition with a foreign key errors out
CREATE TABLE uxmpp_local_parent (b TEXT, a INT UNIQUE REFERENCES ref(a), d INT) PARTITION BY RANGE(a);
CREATE TABLE uxmpp_local_with_fkey (d INT);
ALTER TABLE uxmpp_local_with_fkey ADD CONSTRAINT cl_to_cl FOREIGN KEY(d) REFERENCES uxmpp_local_parent(a);
-- error out
ALTER TABLE uxmpp_local_parent ATTACH PARTITION uxmpp_local_with_fkey DEFAULT;
DROP TABLE uxmpp_local_parent CASCADE;

-- test attaching uxmpp local table to distributed table
-- uxmpp local table should be distributed
CREATE TABLE dist_table_parent (a INT UNIQUE) PARTITION BY RANGE(a);
SELECT CREATE_DISTRIBUTED_TABLE('DIST_TABLE_PARENT','A');
CREATE TABLE uxmpp_local_child (a int unique);
select UXMPP_ADD_LOCAL_TABLE_TO_METADATA('uxmpp_local_child', false);
alter table dist_table_parent attach partition  uxmpp_local_child default ;
select logicalrelid, partmethod from ux_dist_partition where logicalrelid::text in ('DIST_TABLE_PARENT', 'UXMPP_LOCAL_CHILD');

-- test attaching distributed table to uxmpp local table
CREATE TABLE dist_table_child (a INT UNIQUE);
SELECT CREATE_DISTRIBUTED_TABLE('DIST_TABLE_CHILD','A');
CREATE TABLE uxmpp_local_parent (a INT UNIQUE) PARTITION BY RANGE(a);
select UXMPP_ADD_LOCAL_TABLE_TO_METADATA('uxmpp_local_parent', false);
-- this should error out
alter table uxmpp_local_parent attach partition dist_table_child default ;

-- error out attaching
CREATE TABLE ux_local (a INT UNIQUE) PARTITION BY RANGE(a);
CREATE TABLE uxmpp_local_attach_to_uxlocal (a INT UNIQUE) PARTITION BY RANGE(a);
select UXMPP_ADD_LOCAL_TABLE_TO_METADATA('uxmpp_local_attach_to_uxlocal', false);
alter table uxmpp_local_attach_to_uxlocal attach partition ux_local default ;

SELECT MASTER_REMOVE_DISTRIBUTED_TABLE_METADATA_FROM_WORKERS('UXMPP_LOCAL_TABLE_4'::regclass::oid, 'UXMPP_LOCAL_TABLES_MX', 'UXMPP_LOCAL_TABLE_4');

-- both workers should print 0 as MASTER_REMOVE_DISTRIBUTED_TABLE_METADATA_FROM_WORKERS
-- drops the table as well
SELECT RUN_COMMAND_ON_WORKERS(
$$
SELECT COUNT(*) FROM ux_catalog.ux_tables WHERE tablename='UXMPP_LOCAL_TABLE_4'
$$);

-- verify that partitioned uxmpp local tables with dropped columns can be distributed. issue: #5577
CREATE TABLE parent_dropped_col(a int, eventtime date) PARTITION BY RANGE ( eventtime);
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('PARENT_DROPPED_COL');
ALTER TABLE parent_dropped_col DROP column a;
CREATE TABLE parent_dropped_col_1 PARTITION OF parent_dropped_col for VALUES FROM ('2000-01-01') TO ('2001-01-01');
SELECT CREATE_DISTRIBUTED_TABLE('PARENT_DROPPED_COL', 'EVENTTIME');
-- another example to test
CREATE TABLE parent_dropped_col_2(
  col_to_drop_0 text,
  col_to_drop_1 text,
  col_to_drop_2 date,
  col_to_drop_3 inet,
  col_to_drop_4 date,
  measureid integer,
  eventdatetime date,
  measure_data jsonb,
  PRIMARY KEY (measureid, eventdatetime, measure_data))
  PARTITION BY RANGE(eventdatetime);

select UXMPP_ADD_LOCAL_TABLE_TO_METADATA('PARENT_DROPPED_COL_2');
ALTER TABLE parent_dropped_col_2 DROP COLUMN col_to_drop_1;
CREATE TABLE parent_dropped_col_2_2000 PARTITION OF parent_dropped_col_2 FOR VALUES FROM ('2000-01-01') TO ('2001-01-01');

SELECT CREATE_DISTRIBUTED_TABLE('PARENT_DROPPED_COL_2', 'MEASUREID');

-- verify that the partitioned tables are distributed with the correct distribution column
SELECT logicalrelid, partmethod, partkey FROM ux_dist_partition
    WHERE logicalrelid IN ('PARENT_DROPPED_COL'::regclass, 'PARENT_DROPPED_COL_2'::regclass)
        ORDER BY logicalrelid;

-- some tests for view propagation on uxmpp local tables
CREATE TABLE view_tbl_1 (a int);
CREATE TABLE view_tbl_2 (a int);
CREATE SCHEMA viewsc;
-- create dependent views, in a different schema
-- the first one depends on a uxmpp metadata table
CREATE VIEW viewsc.prop_view AS SELECT COUNT (*) FROM view_tbl_1 JOIN ux_dist_node ON view_tbl_1.a=ux_dist_node.nodeid;
CREATE VIEW viewsc.prop_view2 AS SELECT COUNT (*) FROM view_tbl_1;
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('VIEW_TBL_1');
-- verify the shard view is dropped, and created&propagated the correct view
SELECT viewname, definition FROM ux_views WHERE VIEWNAME LIKE 'PROP_VIEW%' ORDER BY viewname;

SELECT RUN_COMMAND_ON_WORKERS($$SELECT COUNT(*) FROM ux_views WHERE VIEWNAME LIKE 'PROP_VIEW%';$$);
SELECT UX_IDENTIFY_OBJECT_AS_ADDRESS(classid, objid, objsubid) from ux_catalog.ux_dist_object where objid IN('viewsc.prop_view'::regclass::oid, 'viewsc.prop_view2'::regclass::oid);
-- drop views
DROP VIEW viewsc.prop_view;
DROP VIEW viewsc.prop_view2;
-- verify dropped on workers
SELECT RUN_COMMAND_ON_WORKERS($$SELECT COUNT(*) FROM ux_views WHERE VIEWNAME LIKE 'PROP_VIEW%';$$);

-- create a view that depends on a ux_ table
CREATE VIEW viewsc.prop_view3 AS SELECT COUNT (*) FROM view_tbl_1 JOIN ux_namespace ON view_tbl_1.a=ux_namespace.nspowner;
-- create a view that depends on two different tables, one of them is local for now
CREATE VIEW viewsc.prop_view4 AS SELECT COUNT (*) FROM view_tbl_1 JOIN view_tbl_2 ON view_tbl_1.a=view_tbl_2.a;
-- distribute the first table
SELECT CREATE_DISTRIBUTED_TABLE('VIEW_TBL_1','A');
-- verify the last view is not distributed
SELECT RUN_COMMAND_ON_WORKERS($$SELECT COUNT(*) FROM ux_views WHERE VIEWNAME LIKE 'PROP_VIEW%';$$);
-- add the other table to metadata, so the local view gets distributed
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('VIEW_TBL_2');
-- verify both views are distributed
SELECT RUN_COMMAND_ON_WORKERS($$SELECT COUNT(*) FROM ux_views WHERE VIEWNAME LIKE 'PROP_VIEW%';$$);
SELECT UX_IDENTIFY_OBJECT_AS_ADDRESS(classid, objid, objsubid) from ux_catalog.ux_dist_object where objid IN('viewsc.prop_view3'::regclass::oid, 'viewsc.prop_view4'::regclass::oid);

-- test with fkey cascading
create table ref_tb(a int primary key);
SELECT CREATE_REFERENCE_TABLE('REF_TB');

CREATE TABLE loc_tb (a int );

CREATE VIEW v100 AS SELECT * FROM loc_tb;
CREATE VIEW v101 AS SELECT * FROM loc_tb JOIN ref_tb USING (a);
CREATE VIEW v102 AS SELECT * FROM v101;

-- a regular matview that depends on local table
CREATE MATERIALIZED VIEW matview_101 AS SELECT * from loc_tb;
-- a matview and a view that depend on the local table + each other
CREATE VIEW v103 AS SELECT * from loc_tb;
CREATE MATERIALIZED VIEW matview_102 AS SELECT * from loc_tb JOIN v103 USING (a);
CREATE OR REPLACE VIEW v103 AS SELECT * from loc_tb JOIN matview_102 USING (a);

-- fails to add local table to metadata, because of the circular dependency
ALTER TABLE loc_tb ADD CONSTRAINT fkey FOREIGN KEY (a) references ref_tb(a);
-- drop the view&matview with circular dependency
DROP VIEW v103 CASCADE;

-- now it should successfully add to metadata and create the views on workers
ALTER TABLE loc_tb ADD CONSTRAINT fkey FOREIGN KEY (a) references ref_tb(a);
-- verify the views are created on workers
select RUN_COMMAND_ON_WORKERS($$SELECT COUNT(*)=0 from uxmpp_local_tables_mx.v100$$);
select RUN_COMMAND_ON_WORKERS($$SELECT COUNT(*)=0 from uxmpp_local_tables_mx.v101$$);
select RUN_COMMAND_ON_WORKERS($$SELECT COUNT(*)=0 from uxmpp_local_tables_mx.v102$$);

CREATE TABLE loc_tb_2 (a int);
CREATE VIEW v104 AS SELECT * from loc_tb_2;

SET client_min_messages TO DEBUG1;
-- verify the CREATE command for the view is generated correctly
ALTER TABLE loc_tb_2 ADD CONSTRAINT fkey_2 FOREIGN KEY (a) references ref_tb(a);
SET client_min_messages TO WARNING;

-- works fine
select RUN_COMMAND_ON_WORKERS($$SELECT COUNT(*) from uxmpp_local_tables_mx.v100, uxmpp_local_tables_mx.v101, uxmpp_local_tables_mx.v102$$);

-- auto undistribute
ALTER TABLE loc_tb DROP CONSTRAINT fkey;
-- fails because fkey is dropped and table is converted to local table
select RUN_COMMAND_ON_WORKERS($$SELECT COUNT(*) from uxmpp_local_tables_mx.v100$$);
select RUN_COMMAND_ON_WORKERS($$SELECT COUNT(*) from uxmpp_local_tables_mx.v101$$);
select RUN_COMMAND_ON_WORKERS($$SELECT COUNT(*) from uxmpp_local_tables_mx.v102$$);

INSERT INTO loc_tb VALUES (1), (2);
-- test a matview with columnar
CREATE MATERIALIZED VIEW matview_columnar USING COLUMNAR AS SELECT * FROM loc_tb WITH DATA;

-- cant recreate matviews, because the size limit is set to zero, by the GUC
SET uxmpp.max_matview_size_to_auto_recreate TO 0;
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('LOC_TB', true);
-- remove the limit
SET uxmpp.max_matview_size_to_auto_recreate TO -1;
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('LOC_TB', true);

-- test REFRESH MAT VIEW
SELECT * FROM matview_101 ORDER BY a;
REFRESH MATERIALIZED VIEW matview_101;
SELECT * FROM matview_101 ORDER BY a;

-- verify columnar matview works on a table added to metadata
SELECT * FROM matview_columnar;
REFRESH MATERIALIZED VIEW matview_columnar;
SELECT * FROM matview_columnar ORDER BY a;

-- test with partitioned tables
SET uxmpp.use_uxmpp_managed_tables TO ON;
CREATE TABLE parent_1 (a INT UNIQUE) PARTITION BY RANGE(a);
SET uxmpp.use_uxmpp_managed_tables TO OFF;

CREATE MATERIALIZED VIEW part_matview1 as SELECT COUNT(*) FROM parent_1 JOIN parent_1 p2 ON (true);
CREATE MATERIALIZED VIEW part_matview2 as SELECT COUNT(*) FROM parent_1 JOIN part_matview1 on (true);

SELECT COUNT(*) FROM uxmpp_local_tables_mx.part_matview1 JOIN uxmpp_local_tables_mx.part_matview2 ON (true);

CREATE TABLE parent_1_child_1 (a int);
CREATE TABLE parent_1_child_2 (a int);

-- create matviews on partition tables
CREATE MATERIALIZED VIEW mv1 AS SELECT * FROM parent_1_child_1;
CREATE MATERIALIZED VIEW mv2 AS SELECT * FROM parent_1_child_2;
CREATE MATERIALIZED VIEW mv3 AS SELECT parent_1_child_2.* FROM parent_1_child_2 JOIN parent_1_child_1 USING(a);
CREATE MATERIALIZED VIEW mv4 AS SELECT * FROM mv3;

alter table parent_1 attach partition parent_1_child_1 FOR VALUES FROM (0) TO (10) ;

-- all matviews work
SELECT COUNT(*) FROM uxmpp_local_tables_mx.mv1;
SELECT COUNT(*) FROM uxmpp_local_tables_mx.mv2;
SELECT COUNT(*) FROM uxmpp_local_tables_mx.mv3;
SELECT COUNT(*) FROM uxmpp_local_tables_mx.mv4;

-- recreate matviews and verify they still work
alter table parent_1 attach partition parent_1_child_2 FOR VALUES FROM (10) TO (20);

SELECT COUNT(*) FROM uxmpp_local_tables_mx.mv1;
SELECT COUNT(*) FROM uxmpp_local_tables_mx.mv2;
SELECT COUNT(*) FROM uxmpp_local_tables_mx.mv3;
SELECT COUNT(*) FROM uxmpp_local_tables_mx.mv4;

-- verify matviews work after undistributing
SELECT UNDISTRIBUTE_TABLE('PARENT_1');
SELECT COUNT(*) FROM uxmpp_local_tables_mx.mv1;
SELECT COUNT(*) FROM uxmpp_local_tables_mx.mv2;
SELECT COUNT(*) FROM uxmpp_local_tables_mx.mv3;
SELECT COUNT(*) FROM uxmpp_local_tables_mx.mv4;

-- test circular dependency detection among views
create table root_tbl (a int);
create materialized view chain_v1 as select * from root_tbl;
create view chain_v2 as select * from chain_v1;
create materialized view chain_v3 as select * from chain_v2;
create or replace view chain_v2 as select * from chain_v1 join chain_v3 using (a);
-- catch circular dependency and error out
select UXMPP_ADD_LOCAL_TABLE_TO_METADATA('ROOT_TBL');
-- same for CREATE_DISTRIBUTED_TABLE
select CREATE_DISTRIBUTED_TABLE('ROOT_TBL','A');
-- fix the circular dependency and add to metadata
create or replace view chain_v2 as select * from chain_v1;
select UXMPP_ADD_LOCAL_TABLE_TO_METADATA('ROOT_TBL');
-- todo: add more matview tests once 5968 and 6028 are fixed

-- cleanup at exit
set client_min_messages to error;
DROP SCHEMA uxmpp_local_tables_mx CASCADE;
