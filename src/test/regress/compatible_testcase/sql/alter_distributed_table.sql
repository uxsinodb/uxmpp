CREATE SCHEMA alter_distributed_table;
SET search_path TO alter_distributed_table;
SET uxmpp.shard_count TO 4;
SET uxmpp.shard_replication_factor TO 1;

CREATE TABLE dist_table (a INT, b INT);
SELECT create_distributed_table ('DIST_TABLE', 'A', colocate_with := 'none');
INSERT INTO dist_table VALUES (1, 1), (2, 2), (3, 3);

CREATE TABLE colocation_table (a INT, b INT);
SELECT create_distributed_table ('COLOCATION_TABLE', 'A', colocate_with := 'none');

CREATE TABLE colocation_table_2 (a INT, b INT);
SELECT create_distributed_table ('COLOCATION_TABLE_2', 'A', colocate_with := 'none');


SELECT table_name, uxmpp_table_type, distribution_column, shard_count FROM public.uxmpp_tables
    WHERE table_name IN ('DIST_TABLE', 'COLOCATION_TABLE', 'COLOCATION_TABLE_2');
SELECT STRING_AGG(table_name::text, ', ' ORDER BY 1) AS "Colocation Groups" FROM public.uxmpp_tables
    WHERE table_name IN ('DIST_TABLE', 'COLOCATION_TABLE', 'COLOCATION_TABLE_2') GROUP BY colocation_id ORDER BY 1;

-- test altering distribution column
SELECT alter_distributed_table('DIST_TABLE', distribution_column := 'B');
SELECT table_name, uxmpp_table_type, distribution_column, shard_count FROM public.uxmpp_tables
    WHERE table_name IN ('DIST_TABLE', 'COLOCATION_TABLE', 'COLOCATION_TABLE_2');
SELECT STRING_AGG(table_name::text, ', ' ORDER BY 1) AS "Colocation Groups" FROM public.uxmpp_tables
    WHERE table_name IN ('DIST_TABLE', 'COLOCATION_TABLE', 'COLOCATION_TABLE_2') GROUP BY colocation_id ORDER BY 1;

-- test altering shard count
SELECT alter_distributed_table('DIST_TABLE', shard_count := 6);
SELECT table_name, uxmpp_table_type, distribution_column, shard_count FROM public.uxmpp_tables
    WHERE table_name IN ('DIST_TABLE', 'COLOCATION_TABLE', 'COLOCATION_TABLE_2');
SELECT STRING_AGG(table_name::text, ', ' ORDER BY 1) AS "Colocation Groups" FROM public.uxmpp_tables
    WHERE table_name IN ('DIST_TABLE', 'COLOCATION_TABLE', 'COLOCATION_TABLE_2') GROUP BY colocation_id ORDER BY 1;

-- right now dist_table has columns a, b, dist_column is b, it has 6 shards
-- column cache is: a pos 1, b pos 2

-- let's add another column
ALTER TABLE dist_table ADD COLUMN c int DEFAULT 1;

-- right now column cache is: a pos 1, b pos 2, c pos 3

-- test using alter_distributed_table to change shard count after dropping one column
ALTER TABLE dist_table DROP COLUMN a;

-- right now column cache is: a pos 1 attisdropped=true, b pos 2, c pos 3

-- let's try changing the shard count
SELECT alter_distributed_table('DIST_TABLE', shard_count := 7, cascade_to_colocated := false);

-- right now column cache is: b pos 1, c pos 2 because a new table has been created
-- check that b is still distribution column
SELECT table_name, uxmpp_table_type, distribution_column, shard_count FROM public.uxmpp_tables
    WHERE table_name = 'DIST_TABLE'::regclass;

-- let's add another column
ALTER TABLE dist_table ADD COLUMN d int DEFAULT 2;

-- right now column cache is: b pos 1, c pos 2, d pos 3, dist_column is b

-- test using alter_distributed_table to change dist. column after dropping one column
ALTER TABLE dist_table DROP COLUMN c;

-- right now column cache is: b pos 1, c pos 2 attisdropped=true, d pos 3

-- let's try changing the distribution column
SELECT alter_distributed_table('DIST_TABLE', distribution_column := 'D');

-- right now column cache is: b pos 1, d pos 2 because a new table has been created
-- check that d is the distribution column
SELECT table_name, uxmpp_table_type, distribution_column, shard_count FROM public.uxmpp_tables
    WHERE table_name = 'DIST_TABLE'::regclass;

-- add another column and undistribute
ALTER TABLE dist_table ADD COLUMN e int DEFAULT 3;
SELECT undistribute_table('DIST_TABLE');

-- right now column cache is: b pos 1, d pos 2, e pos 3, table is not UXmpp table
-- try dropping column and then distributing

ALTER TABLE dist_table DROP COLUMN b;

-- right now column cache is: b pos 1 attisdropped=true, d pos 2, e pos 3

-- distribute with d
SELECT create_distributed_table ('DIST_TABLE', 'D', colocate_with := 'none');

-- check that d is the distribution column
SELECT table_name, uxmpp_table_type, distribution_column, shard_count FROM public.uxmpp_tables
    WHERE table_name = 'DIST_TABLE'::regclass;

-- alter distribution column to e
SELECT alter_distributed_table('DIST_TABLE', distribution_column := 'E');

-- right now column cache is: d pos 1, e pos 2
-- check that e is the distribution column
SELECT table_name, uxmpp_table_type, distribution_column, shard_count FROM public.uxmpp_tables
    WHERE table_name = 'DIST_TABLE'::regclass;

ALTER TABLE dist_table ADD COLUMN a int DEFAULT 4;
ALTER TABLE dist_table ADD COLUMN b int DEFAULT 5;

-- right now column cache is: d pos 1, e pos 2, a pos 3, b pos 4

-- alter distribution column to a
SELECT alter_distributed_table('DIST_TABLE', distribution_column := 'A');

-- right now column cache hasn't changed
-- check that a is the distribution column
SELECT table_name, uxmpp_table_type, distribution_column, shard_count FROM public.uxmpp_tables
    WHERE table_name = 'DIST_TABLE'::regclass;

ALTER TABLE dist_table DROP COLUMN d;
ALTER TABLE dist_table DROP COLUMN e;
-- right now column cache is: d pos 1 attisdropped=true, e pos 2 attisdropped=true, a pos 3, b pos 4

-- alter distribution column to b
SELECT alter_distributed_table('DIST_TABLE', distribution_column := 'B');
-- column cache is: a pos 1, b pos 2 -> configuration with which we started these drop column tests
-- check that b is the distribution column
SELECT table_name, uxmpp_table_type, distribution_column, shard_count FROM public.uxmpp_tables
    WHERE table_name = 'DIST_TABLE'::regclass;

-- test altering colocation, note that shard count will also change
SELECT alter_distributed_table('DIST_TABLE', colocate_with := 'ALTER_DISTRIBUTED_TABLE.colocation_table');
SELECT table_name, uxmpp_table_type, distribution_column, shard_count FROM public.uxmpp_tables
    WHERE table_name IN ('DIST_TABLE', 'COLOCATION_TABLE', 'COLOCATION_TABLE_2');
SELECT STRING_AGG(table_name::text, ', ' ORDER BY 1) AS "Colocation Groups" FROM public.uxmpp_tables
    WHERE table_name IN ('DIST_TABLE', 'COLOCATION_TABLE', 'COLOCATION_TABLE_2') GROUP BY colocation_id ORDER BY 1;

-- test altering shard count with cascading, note that the colocation will be kept
SELECT alter_distributed_table('DIST_TABLE', shard_count := 8, cascade_to_colocated := true);
SELECT table_name, uxmpp_table_type, distribution_column, shard_count FROM public.uxmpp_tables
    WHERE table_name IN ('DIST_TABLE', 'COLOCATION_TABLE', 'COLOCATION_TABLE_2');
SELECT STRING_AGG(table_name::text, ', ' ORDER BY 1) AS "Colocation Groups" FROM public.uxmpp_tables
    WHERE table_name IN ('DIST_TABLE', 'COLOCATION_TABLE', 'COLOCATION_TABLE_2') GROUP BY colocation_id ORDER BY 1;

-- test altering shard count without cascading, note that the colocation will be broken
SELECT alter_distributed_table('DIST_TABLE', shard_count := 10, cascade_to_colocated := false);
SELECT table_name, uxmpp_table_type, distribution_column, shard_count FROM public.uxmpp_tables
    WHERE table_name IN ('DIST_TABLE', 'COLOCATION_TABLE', 'COLOCATION_TABLE_2');
SELECT STRING_AGG(table_name::text, ', ' ORDER BY 1) AS "Colocation Groups" FROM public.uxmpp_tables
    WHERE table_name IN ('DIST_TABLE', 'COLOCATION_TABLE', 'COLOCATION_TABLE_2') GROUP BY colocation_id ORDER BY 1;


-- test partitions
CREATE TABLE partitioned_table (id INT, a INT) PARTITION BY RANGE (id);
SELECT create_distributed_table('PARTITIONED_TABLE', 'ID', colocate_with := 'none');
CREATE TABLE partitioned_table_1_5 PARTITION OF partitioned_table FOR VALUES FROM (1) TO (5);
CREATE TABLE partitioned_table_6_10 PARTITION OF partitioned_table FOR VALUES FROM (6) TO (10);
INSERT INTO partitioned_table VALUES (2, 12), (7, 2);

SELECT logicalrelid::text FROM ux_dist_partition WHERE logicalrelid::regclass::text LIKE 'PARTITIONED\_TABLE%' ORDER BY 1;
SELECT run_command_on_workers($$SELECT COUNT(*) FROM ux_catalog.ux_class WHERE relname LIKE 'PARTITIONED\_TABLE%'$$);
SELECT inhrelid::regclass::text FROM ux_catalog.ux_inherits WHERE inhparent = 'PARTITIONED_TABLE'::regclass ORDER BY 1;
SELECT table_name::text, distribution_column, shard_count FROM public.uxmpp_tables WHERE table_name::text LIKE 'PARTITIONED\_TABLE%' ORDER BY 1;
SELECT * FROM partitioned_table ORDER BY 1, 2;
SELECT * FROM partitioned_table_1_5 ORDER BY 1, 2;
SELECT * FROM partitioned_table_6_10 ORDER BY 1, 2;

-- test altering the parent table
SELECT alter_distributed_table('PARTITIONED_TABLE', shard_count := 10, distribution_column := 'A');

-- test altering the partition
SELECT alter_distributed_table('PARTITIONED_TABLE_1_5', shard_count := 10, distribution_column := 'A');

SELECT logicalrelid::text FROM ux_dist_partition WHERE logicalrelid::regclass::text LIKE 'PARTITIONED\_TABLE%' ORDER BY 1;
SELECT run_command_on_workers($$SELECT COUNT(*) FROM ux_catalog.ux_class WHERE relname LIKE 'PARTITIONED\_TABLE%'$$);
SELECT inhrelid::regclass::text FROM ux_catalog.ux_inherits WHERE inhparent = 'PARTITIONED_TABLE'::regclass ORDER BY 1;
SELECT table_name::text, distribution_column, shard_count FROM public.uxmpp_tables WHERE table_name::text LIKE 'PARTITIONED\_TABLE%' ORDER BY 1;
SELECT * FROM partitioned_table ORDER BY 1, 2;
SELECT * FROM partitioned_table_1_5 ORDER BY 1, 2;
SELECT * FROM partitioned_table_6_10 ORDER BY 1, 2;

-- test altering partitioned table colocate_with:none
CREATE TABLE foo (x int, y int, t timestamptz default now()) PARTITION BY RANGE (t);
CREATE TABLE foo_1 PARTITION of foo for VALUES FROM ('2022-01-01') TO ('2022-12-31');
CREATE TABLE foo_2 PARTITION of foo for VALUES FROM ('2023-01-01') TO ('2023-12-31');

SELECT create_distributed_table('FOO','X');

CREATE TABLE foo_bar (x int, y int, t timestamptz default now()) PARTITION BY RANGE (t);
CREATE TABLE foo_bar_1 PARTITION of foo_bar for VALUES FROM ('2022-01-01') TO ('2022-12-31');
CREATE TABLE foo_bar_2 PARTITION of foo_bar for VALUES FROM ('2023-01-01') TO ('2023-12-31');

SELECT create_distributed_table('FOO_BAR','X');

SELECT COUNT(DISTINCT colocationid) FROM ux_dist_partition WHERE logicalrelid::regclass::text in ('FOO', 'FOO_1', 'FOO_2', 'FOO_BAR', 'FOO_BAR_1', 'FOO_BAR_2');

SELECT alter_distributed_table('FOO', colocate_with => 'none');

SELECT COUNT(DISTINCT colocationid) FROM ux_dist_partition WHERE logicalrelid::regclass::text in ('FOO', 'FOO_1', 'FOO_2', 'FOO_BAR', 'FOO_BAR_1', 'FOO_BAR_2');

-- test references
CREATE TABLE referenced_dist_table (a INT UNIQUE);
CREATE TABLE referenced_ref_table (a INT UNIQUE);
CREATE TABLE table_with_references (a1 INT UNIQUE REFERENCES referenced_dist_table(a), a2 INT REFERENCES referenced_ref_table(a));
CREATE TABLE referencing_dist_table (a INT REFERENCES table_with_references(a1));

SELECT create_distributed_table('REFERENCED_DIST_TABLE', 'A', colocate_with:='none');
SELECT create_reference_table('REFERENCED_REF_TABLE');
SELECT create_distributed_table('TABLE_WITH_REFERENCES', 'A1', colocate_with:='REFERENCED_DIST_TABLE');
SELECT create_distributed_table('REFERENCING_DIST_TABLE', 'A', colocate_with:='REFERENCED_DIST_TABLE');

SET client_min_messages TO WARNING;
SELECT conrelid::regclass::text AS "Referencing Table", ux_get_constraintdef(oid, true) AS "Definition" FROM  ux_constraint
    WHERE (conrelid::regclass::text = 'TABLE_WITH_REFERENCES' OR confrelid::regclass::text = 'TABLE_WITH_REFERENCES') AND contype = 'f' ORDER BY 1,2;
SELECT alter_distributed_table('TABLE_WITH_REFERENCES', shard_count := 12, cascade_to_colocated := true);
SELECT conrelid::regclass::text AS "Referencing Table", ux_get_constraintdef(oid, true) AS "Definition" FROM  ux_constraint
    WHERE (conrelid::regclass::text = 'TABLE_WITH_REFERENCES' OR confrelid::regclass::text = 'TABLE_WITH_REFERENCES') AND contype = 'f' ORDER BY 1,2;
SELECT alter_distributed_table('TABLE_WITH_REFERENCES', shard_count := 10, cascade_to_colocated := false);
SELECT conrelid::regclass::text AS "Referencing Table", ux_get_constraintdef(oid, true) AS "Definition" FROM  ux_constraint
    WHERE (conrelid::regclass::text = 'TABLE_WITH_REFERENCES' OR confrelid::regclass::text = 'TABLE_WITH_REFERENCES') AND contype = 'f' ORDER BY 1,2;


-- check when multi shard modify mode is set to sequential
SELECT alter_distributed_table('REFERENCED_DIST_TABLE', colocate_with:='none');
CREATE TABLE ref_to_dist_table(a INT REFERENCES referenced_dist_table(a));
CREATE TABLE ref_to_ref_table(a INT REFERENCES referenced_ref_table(a));
SELECT create_distributed_table('REF_TO_DIST_TABLE', 'A', colocate_with:='REFERENCED_DIST_TABLE');
SELECT create_distributed_table('REF_TO_REF_TABLE', 'A', colocate_with:='none');

-- alter a table referencing a reference table
SELECT alter_distributed_table('REF_TO_REF_TABLE', shard_count:=6);

-- let's create a table that is not colocated with a table that references a reference table
CREATE TABLE col_with_ref_to_dist (a INT);
SELECT create_distributed_table('COL_WITH_REF_TO_DIST', 'A', colocate_with:='REF_TO_DIST_TABLE');
-- and create a table colocated with a table that references a reference table
CREATE TABLE col_with_ref_to_ref (a INT);
SELECT alter_distributed_table('REF_TO_REF_TABLE', colocate_with:='none');
SELECT create_distributed_table('COL_WITH_REF_TO_REF', 'A', colocate_with:='REF_TO_REF_TABLE');

-- alter a table colocated with a table referencing a reference table with cascading
SELECT alter_distributed_table('COL_WITH_REF_TO_REF', shard_count:=8, cascade_to_colocated:=true);
-- alter a table colocated with a table referencing a reference table without cascading
SELECT alter_distributed_table('COL_WITH_REF_TO_REF', shard_count:=10, cascade_to_colocated:=false);
-- alter a table not colocated with a table referencing a reference table with cascading
SELECT alter_distributed_table('COL_WITH_REF_TO_DIST', shard_count:=6, cascade_to_colocated:=true);


-- test altering columnar table
CREATE TABLE columnar_table (a INT) USING columnar;
SELECT create_distributed_table('COLUMNAR_TABLE', 'A', colocate_with:='none');
SELECT table_name::text, shard_count, access_method FROM public.uxmpp_tables WHERE table_name::text = 'COLUMNAR_TABLE';
SELECT alter_distributed_table('COLUMNAR_TABLE', shard_count:=6);
SELECT table_name::text, shard_count, access_method FROM public.uxmpp_tables WHERE table_name::text = 'COLUMNAR_TABLE';


-- test complex cascade operations
CREATE TABLE cas_1 (a INT UNIQUE);
CREATE TABLE cas_2 (a INT UNIQUE);

CREATE TABLE cas_3 (a INT UNIQUE);
CREATE TABLE cas_4 (a INT UNIQUE);

CREATE TABLE cas_par (a INT UNIQUE) PARTITION BY RANGE(a);
CREATE TABLE cas_par_1 PARTITION OF cas_par FOR VALUES FROM (1) TO (4);
CREATE TABLE cas_par_2 PARTITION OF cas_par FOR VALUES FROM (5) TO (8);

CREATE TABLE cas_col (a INT UNIQUE);

-- add foreign keys from and to partitions
ALTER TABLE cas_par_1 ADD CONSTRAINT fkey_from_par_1 FOREIGN KEY (a) REFERENCES cas_1(a);
ALTER TABLE cas_2 ADD CONSTRAINT fkey_to_par_1 FOREIGN KEY (a) REFERENCES cas_par_1(a);

ALTER TABLE cas_par ADD CONSTRAINT fkey_from_par FOREIGN KEY (a) REFERENCES cas_3(a);
ALTER TABLE cas_4 ADD CONSTRAINT fkey_to_par FOREIGN KEY (a) REFERENCES cas_par(a);

-- distribute all the tables
SELECT create_distributed_table('CAS_1', 'A', colocate_with:='none');
SELECT create_distributed_table('CAS_3', 'A', colocate_with:='CAS_1');
SELECT create_distributed_table('CAS_PAR', 'A', colocate_with:='CAS_1');
SELECT create_distributed_table('CAS_2', 'A', colocate_with:='CAS_1');
SELECT create_distributed_table('CAS_4', 'A', colocate_with:='CAS_1');
SELECT create_distributed_table('CAS_COL', 'A', colocate_with:='CAS_1');

SELECT conrelid::regclass::text AS "Referencing Table", ux_get_constraintdef(oid, true) AS "Definition" FROM  ux_constraint
    WHERE (conrelid::regclass::text = 'CAS_PAR_1' OR confrelid::regclass::text = 'CAS_PAR_1') ORDER BY 1, 2;
SELECT inhrelid::regclass::text FROM ux_catalog.ux_inherits WHERE inhparent = 'CAS_PAR'::regclass ORDER BY 1;

-- alter the cas_col and cascade the change
SELECT alter_distributed_table('CAS_COL', shard_count:=6, cascade_to_colocated:=true);

SELECT conrelid::regclass::text AS "Referencing Table", ux_get_constraintdef(oid, true) AS "Definition" FROM  ux_constraint
    WHERE (conrelid::regclass::text = 'CAS_PAR_1' OR confrelid::regclass::text = 'CAS_PAR_1') ORDER BY 1, 2;
SELECT inhrelid::regclass::text FROM ux_catalog.ux_inherits WHERE inhparent = 'CAS_PAR'::regclass ORDER BY 1;
SET client_min_messages TO DEFAULT;


-- test changing dist column and colocating partitioned table without changing shard count
CREATE TABLE col_table (a INT);
SELECT create_distributed_table('COL_TABLE', 'A', colocate_with:='none');
CREATE TABLE par_table (a BIGINT, b INT) PARTITION BY RANGE (a);
SELECT create_distributed_table('PAR_TABLE', 'A', colocate_with:='none');
CREATE TABLE par_table_1 (a BIGINT, b INT);
SELECT create_distributed_table('PAR_TABLE_1', 'A', colocate_with:='PAR_TABLE');
ALTER TABLE par_table ATTACH PARTITION par_table_1 FOR VALUES FROM (1) TO (5);

SELECT alter_distributed_table('PAR_TABLE', distribution_column:='B', colocate_with:='COL_TABLE');


-- test changing shard count into a default colocation group with shard split
-- ensure there is no colocation group with 23 shards
SELECT count(*) FROM UX_DIST_COLOCATION WHERE shardcount = 23;
SET uxmpp.shard_count TO 23;

CREATE TABLE shard_split_table (a int, b int);
SELECT create_distributed_table ('SHARD_SPLIT_TABLE', 'A');
SELECT 1 FROM isolate_tenant_to_new_shard('SHARD_SPLIT_TABLE', 5, shard_transfer_mode => 'BLOCK_WRITES');

-- show the difference in ux_dist_colocation and uxmpp_tables shard counts
SELECT
	(
		SELECT shardcount FROM ux_dist_colocation WHERE colocationid IN
		(
			SELECT colocation_id FROM public.uxmpp_tables WHERE table_name = 'SHARD_SPLIT_TABLE'::regclass
		)
	) AS "UX_DIST_COLOCATION",
	(SELECT shard_count FROM public.uxmpp_tables WHERE table_name = 'SHARD_SPLIT_TABLE'::regclass) AS "uxmpp_tables";

SET uxmpp.shard_count TO 4;

-- distribute another table and then change shard count to 23
CREATE TABLE shard_split_table_2 (a int, b int);
SELECT create_distributed_table ('SHARD_SPLIT_TABLE_2', 'A');
SELECT alter_distributed_table ('SHARD_SPLIT_TABLE_2', shard_count:=23, cascade_to_colocated:=false);

SELECT a.colocation_id = b.colocation_id FROM public.uxmpp_tables a, public.uxmpp_tables b
	WHERE a.table_name = 'SHARD_SPLIT_TABLE'::regclass AND b.table_name = 'SHARD_SPLIT_TABLE_2'::regclass;

SELECT shard_count FROM public.uxmpp_tables WHERE table_name = 'SHARD_SPLIT_TABLE_2'::regclass;


-- test messages
-- test nothing to change
SELECT alter_distributed_table('DIST_TABLE');
SELECT alter_distributed_table('DIST_TABLE', cascade_to_colocated := false);

-- no operation UDF calls
SELECT alter_distributed_table('DIST_TABLE', distribution_column := 'B');
SELECT alter_distributed_table('DIST_TABLE', shard_count := 10);
-- first colocate the tables, then try to re-colococate
SELECT alter_distributed_table('DIST_TABLE', colocate_with := 'COLOCATION_TABLE');
SELECT alter_distributed_table('DIST_TABLE', colocate_with := 'COLOCATION_TABLE');

-- test some changes while keeping others same
-- shouldn't error but should have notices about no-change parameters
SELECT alter_distributed_table('DIST_TABLE', distribution_column:='B', shard_count:=4, cascade_to_colocated:=false);
SELECT alter_distributed_table('DIST_TABLE', shard_count:=4, colocate_with:='COLOCATION_TABLE_2');
SELECT alter_distributed_table('DIST_TABLE', colocate_with:='COLOCATION_TABLE_2', distribution_column:='A');

-- test cascading distribution column, should error
SELECT alter_distributed_table('DIST_TABLE', distribution_column := 'B', cascade_to_colocated := true);
SELECT alter_distributed_table('DIST_TABLE', distribution_column := 'B', shard_count:=12, colocate_with:='COLOCATION_TABLE_2', cascade_to_colocated := true);

-- test nothing to cascade
SELECT alter_distributed_table('DIST_TABLE', cascade_to_colocated := true);

-- test cascading colocate_with := 'none'
SELECT alter_distributed_table('DIST_TABLE', colocate_with := 'none', cascade_to_colocated := true);

-- test changing shard count of a colocated table without cascade_to_colocated, should error
SELECT alter_distributed_table('DIST_TABLE', shard_count := 14);

-- test changing shard count of a non-colocated table without cascade_to_colocated, shouldn't error
SELECT alter_distributed_table('DIST_TABLE', colocate_with := 'none');
SELECT alter_distributed_table('DIST_TABLE', shard_count := 14);

-- test altering a table into colocating with a table but giving a different shard count
SELECT alter_distributed_table('DIST_TABLE', colocate_with := 'COLOCATION_TABLE', shard_count := 16);

-- test colocation with distribution columns with different data types
CREATE TABLE different_type_table (a TEXT);
SELECT create_distributed_table('DIFFERENT_TYPE_TABLE', 'A');

SELECT alter_distributed_table('DIST_TABLE', colocate_with := 'DIFFERENT_TYPE_TABLE');
SELECT alter_distributed_table('DIST_TABLE', distribution_column := 'A', colocate_with := 'DIFFERENT_TYPE_TABLE');

-- test shard_count := 0
SELECT alter_distributed_table('DIST_TABLE', shard_count := 0);

-- test colocating with non-distributed table
CREATE TABLE reference_table (a INT);
SELECT create_reference_table('REFERENCE_TABLE');
SELECT alter_distributed_table('DIST_TABLE', colocate_with:='REFERENCE_TABLE');

-- test append table
CREATE TABLE append_table (a INT);
SELECT create_distributed_table('APPEND_TABLE', 'A', 'APPEND');
SELECT alter_distributed_table('APPEND_TABLE', shard_count:=6);

-- test keeping dependent materialized views
CREATE TABLE mat_view_test (a int, b int);
SELECT create_distributed_table('MAT_VIEW_TEST', 'A');
INSERT INTO mat_view_test VALUES (1,1), (2,2);
CREATE MATERIALIZED VIEW mat_view AS SELECT * FROM mat_view_test;
SELECT alter_distributed_table('MAT_VIEW_TEST', shard_count := 5, cascade_to_colocated := false);
SELECT * FROM mat_view ORDER BY a;

-- test long table names
SET client_min_messages TO DEBUG1;
CREATE TABLE ABCDE_012345678901234567890123456789012345 (X INT, Y INT);
SELECT CREATE_DISTRIBUTED_TABLE('ABCDE_012345678901234567890123456789012345', 'X');
SELECT ALTER_DISTRIBUTED_TABLE('ABCDE_012345678901234567890123456789012345', DISTRIBUTION_COLUMN := 'Y');
RESET client_min_messages;

-- test long partitioned table names
CREATE TABLE partition_lengths
(
    tenant_id integer NOT NULL,
    timeperiod timestamp without time zone NOT NULL,
    inserted_utc timestamp without time zone NOT NULL DEFAULT now()
) PARTITION BY RANGE (timeperiod);

SELECT create_distributed_table('PARTITION_LENGTHS', 'TENANT_ID');
CREATE TABLE partition_lengths_p2020_09_28_123456789012 PARTITION OF partition_lengths FOR VALUES FROM ('2020-09-28 00:00:00') TO ('2020-09-29 00:00:00');

-- verify alter_distributed_table works with long partition names
SELECT alter_distributed_table('PARTITION_LENGTHS', shard_count := 29, cascade_to_colocated := false);

-- test long partition table names
ALTER TABLE partition_lengths_p2020_09_28_123456789012 RENAME TO partition_lengths_p2020_09_28;
ALTER TABLE partition_lengths RENAME TO partition_lengths_123456789012345678901234;

-- verify alter_distributed_table works with long partitioned table names
-- SELECT alter_distributed_table('PARTITION_LENGTHS_123456789012345678901234', shard_count := 17, cascade_to_colocated := false);

-- verify that alter_distributed_table doesn't change the access methods for the views on the table
CREATE TABLE test_am_matview(a int);
SELECT create_distributed_table('TEST_AM_MATVIEW' ,'A', colocate_with:='none');
CREATE MATERIALIZED VIEW test_mat_view_am USING COLUMNAR AS SELECT count(*), a FROM test_am_matview GROUP BY a ;
SELECT alter_distributed_table('TEST_AM_MATVIEW', shard_count:= 52);
SELECT amname FROM ux_am WHERE oid IN (SELECT relam FROM ux_class WHERE relname ='TEST_MAT_VIEW_AM');

-- verify that alter_distributed_table works if it has dependent views and materialized views
-- set colocate_with explicitly to not to affect other tables
CREATE SCHEMA schema_to_test_alter_dist_table;
SET search_path to schema_to_test_alter_dist_table;

CREATE TABLE test_alt_dist_table_1(a int, b int);
SELECT create_distributed_table('TEST_ALT_DIST_TABLE_1', 'A', colocate_with => 'none');

CREATE TABLE test_alt_dist_table_2(a int, b int);
SELECT create_distributed_table('TEST_ALT_DIST_TABLE_2', 'A', colocate_with => 'TEST_ALT_DIST_TABLE_1');

CREATE VIEW dependent_view_1 AS SELECT test_alt_dist_table_2.* FROM test_alt_dist_table_2;
CREATE VIEW dependent_view_2 AS SELECT test_alt_dist_table_2.* FROM test_alt_dist_table_2 JOIN test_alt_dist_table_1 USING(a);

CREATE MATERIALIZED VIEW dependent_mat_view_1 AS SELECT test_alt_dist_table_2.* FROM test_alt_dist_table_2;

-- Alter owner to make sure that alter_distributed_table doesn't change view's owner
SET client_min_messages TO WARNING;
CREATE USER alter_dist_table_test_user;
SELECT 1 FROM run_command_on_workers($$CREATE USER alter_dist_table_test_user$$);

ALTER VIEW dependent_view_1 OWNER TO alter_dist_table_test_user;
ALTER VIEW dependent_view_2 OWNER TO alter_dist_table_test_user;
ALTER MATERIALIZED VIEW dependent_mat_view_1 OWNER TO alter_dist_table_test_user;

SELECT alter_distributed_table('TEST_ALT_DIST_TABLE_1', shard_count:=12, cascade_to_colocated:=true);
SELECT viewowner FROM ux_views WHERE viewname IN ('DEPENDENT_VIEW_1', 'DEPENDENT_VIEW_2');
SELECT matviewowner FROM ux_matviews WHERE matviewname = 'DEPENDENT_MAT_VIEW_1';

-- Check the existence of the view on the worker node as well
SELECT run_command_on_workers($$SELECT viewowner FROM ux_views WHERE viewname = 'DEPENDENT_VIEW_1'$$);
SELECT run_command_on_workers($$SELECT viewowner FROM ux_views WHERE viewname = 'DEPENDENT_VIEW_2'$$);
-- It is expected to not have mat view on worker node
SELECT run_command_on_workers($$SELECT count(*) FROM ux_matviews WHERE matviewname = 'DEPENDENT_MAT_VIEW_1';$$);
RESET search_path;

DROP SCHEMA alter_distributed_table CASCADE;
DROP SCHEMA schema_to_test_alter_dist_table CASCADE;
