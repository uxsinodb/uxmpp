-- test for Uxdb version
-- should error before UX12
CREATE TABLE alter_am_ux_version_table (a INT);
SELECT alter_table_set_access_method('ALTER_AM_UX_VERSION_TABLE', 'COLUMNAR');
DROP TABLE alter_am_ux_version_table;


CREATE SCHEMA alter_table_set_access_method;
SET search_path TO alter_table_set_access_method;
SET uxmpp.shard_count TO 4;
SET uxmpp.shard_replication_factor TO 1;

SELECT public.run_command_on_coordinator_and_workers($Q$
	CREATE FUNCTION fake_am_handler(internal)
	RETURNS table_am_handler
	AS 'UXMPP'
	LANGUAGE C;
	CREATE ACCESS METHOD fake_am TYPE TABLE HANDLER fake_am_handler;
$Q$);

CREATE TABLE dist_table (a INT, b INT);
SELECT create_distributed_table ('DIST_TABLE', 'A');
INSERT INTO dist_table VALUES (1, 1), (2, 2), (3, 3);

SELECT table_name, access_method FROM public.uxmpp_tables WHERE table_name::text = 'DIST_TABLE' ORDER BY 1;
SELECT alter_table_set_access_method('DIST_TABLE', 'COLUMNAR');
SELECT table_name, access_method FROM public.uxmpp_tables WHERE table_name::text = 'DIST_TABLE' ORDER BY 1;


-- test partitions
CREATE TABLE partitioned_table (id INT, a INT) PARTITION BY RANGE (id);
CREATE TABLE partitioned_table_1_5 PARTITION OF partitioned_table FOR VALUES FROM (1) TO (5);
CREATE TABLE partitioned_table_6_10 PARTITION OF partitioned_table FOR VALUES FROM (6) TO (10);
SELECT create_distributed_table('PARTITIONED_TABLE', 'ID');
INSERT INTO partitioned_table VALUES (2, 12), (7, 2);

SELECT logicalrelid::text FROM ux_dist_partition WHERE logicalrelid::regclass::text LIKE 'PARTITIONED\_TABLE%' ORDER BY 1;
SELECT run_command_on_workers($$SELECT COUNT(*) FROM ux_catalog.ux_class WHERE relname LIKE 'PARTITIONED\_TABLE%'$$);
SELECT inhrelid::regclass::text FROM ux_catalog.ux_inherits WHERE inhparent = 'PARTITIONED_TABLE'::regclass ORDER BY 1;
SELECT table_name::text, access_method FROM public.uxmpp_tables WHERE table_name::text LIKE 'PARTITIONED\_TABLE%' ORDER BY 1;
SELECT * FROM partitioned_table ORDER BY 1, 2;
SELECT * FROM partitioned_table_1_5 ORDER BY 1, 2;
SELECT * FROM partitioned_table_6_10 ORDER BY 1, 2;

-- altering partitioned tables' access methods is not supported
SELECT alter_table_set_access_method('PARTITIONED_TABLE', 'COLUMNAR');
-- test altering the partition's access method
SELECT alter_table_set_access_method('PARTITIONED_TABLE_1_5', 'COLUMNAR');

SELECT logicalrelid::text FROM ux_dist_partition WHERE logicalrelid::regclass::text LIKE 'PARTITIONED\_TABLE%' ORDER BY 1;
SELECT run_command_on_workers($$SELECT COUNT(*) FROM ux_catalog.ux_class WHERE relname LIKE 'PARTITIONED\_TABLE%'$$);
SELECT inhrelid::regclass::text FROM ux_catalog.ux_inherits WHERE inhparent = 'PARTITIONED_TABLE'::regclass ORDER BY 1;
SELECT table_name::text, access_method FROM public.uxmpp_tables WHERE table_name::text LIKE 'PARTITIONED\_TABLE%' ORDER BY 1;
SELECT * FROM partitioned_table ORDER BY 1, 2;
SELECT * FROM partitioned_table_1_5 ORDER BY 1, 2;
SELECT * FROM partitioned_table_6_10 ORDER BY 1, 2;

-- try to compress partitions with an integer partition column
CALL alter_old_partitions_set_access_method('PARTITIONED_TABLE', '2021-01-01', 'COLUMNAR');

CREATE TABLE time_partitioned (event_time timestamp, event int) partition by range (event_time);
SELECT create_distributed_table('TIME_PARTITIONED', 'EVENT_TIME');
CREATE TABLE time_partitioned_d00 PARTITION OF time_partitioned FOR VALUES FROM ('2000-01-01') TO ('2009-12-31');
CREATE TABLE time_partitioned_d10 PARTITION OF time_partitioned FOR VALUES FROM ('2010-01-01') TO ('2019-12-31');
CREATE TABLE time_partitioned_d20 PARTITION OF time_partitioned FOR VALUES FROM ('2020-01-01') TO ('2029-12-31');
INSERT INTO time_partitioned VALUES ('2005-01-01', 1);
INSERT INTO time_partitioned VALUES ('2015-01-01', 2);
INSERT INTO time_partitioned VALUES ('2025-01-01', 3);

\set VERBOSITY terse

-- compress no partitions
CALL alter_old_partitions_set_access_method('TIME_PARTITIONED', '1999-01-01', 'COLUMNAR');
SELECT partition, access_method FROM time_partitions WHERE parent_table = 'TIME_PARTITIONED'::regclass ORDER BY partition::text;
SELECT event FROM time_partitioned ORDER BY 1;

-- compress 2 old partitions
CALL alter_old_partitions_set_access_method('TIME_PARTITIONED', '2021-01-01', 'COLUMNAR');
SELECT partition, access_method FROM time_partitions WHERE parent_table = 'TIME_PARTITIONED'::regclass ORDER BY partition::text;
SELECT event FROM time_partitioned ORDER BY 1;

-- will not be compressed again
CALL alter_old_partitions_set_access_method('TIME_PARTITIONED', '2021-01-01', 'COLUMNAR');
SELECT partition, access_method FROM time_partitions WHERE parent_table = 'TIME_PARTITIONED'::regclass ORDER BY partition::text;
SELECT event FROM time_partitioned ORDER BY 1;

-- back to heap
CALL alter_old_partitions_set_access_method('TIME_PARTITIONED', '2021-01-01', 'HEAP');
SELECT partition, access_method FROM time_partitions WHERE parent_table = 'TIME_PARTITIONED'::regclass ORDER BY partition::text;
SELECT event FROM time_partitioned ORDER BY 1;

\set VERBOSITY default

DROP TABLE time_partitioned;

-- test altering a table with index to columnar
CREATE TABLE index_table (a INT) USING heap;
CREATE INDEX idx1 ON index_table (a);
-- also create an index with statistics
CREATE INDEX idx2 ON index_table ((a+1));
ALTER INDEX idx2 ALTER COLUMN 1 SET STATISTICS 300;
SELECT indexname FROM ux_indexes WHERE schemaname = 'ALTER_TABLE_SET_ACCESS_METHOD' AND TABLENAME = 'INDEX_TABLE' order by indexname;
SELECT a.amname FROM ux_class c, ux_am a where c.relname = 'INDEX_TABLE' AND c.relnamespace = 'ALTER_TABLE_SET_ACCESS_METHOD'::regnamespace AND c.relam = a.oid;
SELECT alter_table_set_access_method('INDEX_TABLE', 'COLUMNAR');
SELECT indexname FROM ux_indexes WHERE schemaname = 'ALTER_TABLE_SET_ACCESS_METHOD' AND tablename = 'INDEX_TABLE' order by indexname;
SELECT a.amname FROM ux_class c, ux_am a where c.relname = 'INDEX_TABLE' AND c.relnamespace = 'ALTER_TABLE_SET_ACCESS_METHOD'::regnamespace AND c.relam = a.oid;

CREATE TABLE "HEAP_\'TBL" (
  c1 CIRCLE,
  c2 TEXT,
  i int4[],
  p point,
  a int,
  EXCLUDE USING gist
    (c1 WITH &&, (c2::circle) WITH &&)
    WHERE (circle_center(c1) <> '(0,0)'),
  EXCLUDE USING btree
    (a WITH =)
	INCLUDE(p)
	WHERE (c2 < 'ASTRING')
);

CREATE INDEX heap_tbl_gin ON "HEAP_\'TBL" USING gin (i);
CREATE INDEX "HEAP_TBL_\'GIST" ON "HEAP_\'TBL" USING gist(p);
CREATE INDEX heap_tbl_brin ON "HEAP_\'TBL" USING brin (a) WITH (pages_per_range = 1);

CREATE INDEX heap_tbl_hash ON "HEAP_\'TBL" USING hash (c2);
ALTER TABLE "HEAP_\'TBL" ADD CONSTRAINT heap_tbl_unique UNIQUE (c2);

CREATE UNIQUE INDEX "HEAP_TBL_\'BTREE" ON "HEAP_\'TBL" USING btree (a);
ALTER TABLE "HEAP_\'TBL" ADD CONSTRAINT "HEAP_TBL_\'PKEY" PRIMARY KEY USING INDEX "HEAP_TBL_\'BTREE";

SELECT indexname FROM ux_indexes
WHERE schemaname = 'ALTER_TABLE_SET_ACCESS_METHOD' AND
      tablename = 'HEAP_\''TBL'
ORDER BY indexname;

SELECT conname FROM ux_constraint
WHERE conrelid = 'HEAP_\''TBL'::regclass
ORDER BY conname;

SELECT alter_table_set_access_method('HEAP_\''TBL', 'COLUMNAR');

SELECT indexname FROM ux_indexes
WHERE schemaname = 'ALTER_TABLE_SET_ACCESS_METHOD' AND
      tablename = 'HEAP_\''TBL'
ORDER BY indexname;

SELECT conname FROM ux_constraint
WHERE conrelid = 'HEAP_\''TBL'::regclass
ORDER BY conname;

-- test different table types
SET client_min_messages to WARNING;
SELECT 1 FROM master_add_node('localhost', :MASTER_PORT, groupId := 0);
SET client_min_messages to DEFAULT;
CREATE TABLE table_type_dist (a INT);
SELECT create_distributed_table('TABLE_TYPE_DIST', 'A');
CREATE TABLE table_type_ref (a INT);
SELECT create_reference_table('TABLE_TYPE_REF');
CREATE TABLE table_type_uxmpp_local(a INT);
SELECT uxmpp_add_local_table_to_metadata('TABLE_TYPE_UXMPP_LOCAL');
CREATE TABLE table_type_ux_local (a INT);

SELECT table_name, uxmpp_table_type, distribution_column, shard_count, access_method FROM public.uxmpp_tables WHERE table_name::text LIKE 'TABLE\_TYPE%' ORDER BY 1;
SELECT c.relname, a.amname FROM ux_class c, ux_am a where c.relname SIMILAR TO 'TABLE_TYPE\D*' AND c.relnamespace = 'ALTER_TABLE_SET_ACCESS_METHOD'::regnamespace AND c.relam = a.oid;

SELECT alter_table_set_access_method('TABLE_TYPE_DIST', 'COLUMNAR');
SELECT alter_table_set_access_method('TABLE_TYPE_REF', 'COLUMNAR');
SELECT alter_table_set_access_method('TABLE_TYPE_UX_LOCAL', 'COLUMNAR');
SELECT alter_table_set_access_method('TABLE_TYPE_UXMPP_LOCAL', 'COLUMNAR');

SELECT table_name, uxmpp_table_type, distribution_column, shard_count, access_method FROM public.uxmpp_tables WHERE table_name::text LIKE 'TABLE\_TYPE%' ORDER BY 1;
SELECT c.relname, a.amname FROM ux_class c, ux_am a where c.relname SIMILAR TO 'TABLE_TYPE\D*' AND c.relnamespace = 'ALTER_TABLE_SET_ACCESS_METHOD'::regnamespace AND c.relam = a.oid;

-- test when the parent of a partition has foreign key to a reference table
create table test_pk(n int primary key);
create table test_fk_p(i int references test_pk(n)) partition by range(i);
create table test_fk_p0 partition of test_fk_p for values from (0) to (10);
create table test_fk_p1 partition of test_fk_p for values from (10) to (20);
select alter_table_set_access_method('TEST_FK_P1', 'COLUMNAR');

-- test changing into same access method
CREATE TABLE same_access_method (a INT);
SELECT alter_table_set_access_method('SAME_ACCESS_METHOD', 'HEAP');

-- test keeping dependent materialized views
CREATE TABLE mat_view_test (a int);
INSERT INTO mat_view_test VALUES (1), (2);
CREATE MATERIALIZED VIEW mat_view AS SELECT * FROM mat_view_test;
SELECT alter_table_set_access_method('MAT_VIEW_TEST','COLUMNAR');
SELECT * FROM mat_view ORDER BY a;

CREATE SEQUENCE c_seq;
CREATE TABLE local(a int, b bigserial, c int default nextval('C_SEQ'));
INSERT INTO local VALUES (3);
create materialized view m_local as select * from local;
create view v_local as select * from local;


CREATE TABLE ref(a int);
SELECT create_Reference_table('REF');
INSERT INTO ref VALUES (4),(5);
create materialized view m_ref as select * from ref;
create view v_ref as select * from ref;


CREATE TABLE dist(a int);
SELECT create_distributed_table('DIST', 'A');
INSERT INTO dist VALUES (7),(9);
create materialized view m_dist as select * from dist;
create view v_dist as select * from dist;

\set VERBOSITY terse

select alter_table_set_access_method('LOCAL','COLUMNAR');
select alter_table_set_access_method('REF','COLUMNAR');
select alter_table_set_access_method('DIST','COLUMNAR');

SELECT alter_distributed_table('DIST', shard_count:=1, cascade_to_colocated:=false);

select alter_table_set_access_method('LOCAL','HEAP');
select alter_table_set_access_method('REF','HEAP');
select alter_table_set_access_method('DIST','HEAP');

\set VERBOSITY default

SELECT * FROM m_local;
SELECT * FROM m_ref;
SELECT * FROM m_dist;


SELECT * FROM v_local;
SELECT * FROM v_ref;
SELECT * FROM v_dist;

SELECT relname, relkind
	FROM ux_class
	WHERE relname IN (
		'V_DIST',
		'V_REF',
		'V_LOCAL',
		'M_DIST',
		'M_REF',
		'M_LOCAL'
	)
	ORDER BY relname ASC;

-- test long table names
SET CLIENT_MIN_MESSAGES TO DEBUG1;
CREATE TABLE ABCDE_012345678901234567890123456789012345 (X INT, Y INT);
SELECT CREATE_DISTRIBUTED_TABLE('ABCDE_012345678901234567890123456789012345', 'X');
SELECT ALTER_TABLE_SET_ACCESS_METHOD('ABCDE_012345678901234567890123456789012345', 'COLUMNAR');
SELECT * FROM ABCDE_012345678901234567890123456789012345;
RESET CLIENT_MIN_MESSAGES;

create table events (event_id bigserial, event_time timestamptz default now(), payload text);
create index on events (event_id);
insert into events (payload) select 'HELLO-'||s from generate_series(1,10) s;

BEGIN;
  SET LOCAL force_parallel_mode = regress;
  SET LOCAL min_parallel_table_scan_size = 1;
  SET LOCAL parallel_tuple_cost = 0;
  SET LOCAL max_parallel_workers = 4;
  SET LOCAL max_parallel_workers_per_gather = 4;
  select alter_table_set_access_method('EVENTS', 'COLUMNAR');
COMMIT;

--create the view to test alter table set access method on it
CREATE TABLE view_test_table (id int, val int, flag bool, kind int);
SELECT create_distributed_table('VIEW_TEST_TABLE','ID');
INSERT INTO view_test_table VALUES (1, 1, true, 99), (2, 2, false, 99), (2, 3, true, 88);
CREATE VIEW view_test_view AS SELECT * FROM view_test_table;

-- error out when attempting to set access method of a view.
select alter_table_set_access_method('VIEW_TEST_VIEW','COLUMNAR');

SET client_min_messages TO WARNING;
DROP SCHEMA alter_table_set_access_method CASCADE;
SELECT 1 FROM master_remove_node('localhost', :MASTER_PORT);
