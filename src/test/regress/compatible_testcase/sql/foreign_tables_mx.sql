\set VERBOSITY terse

SET uxmpp.next_shard_id TO 1508000;
SET uxmpp.shard_replication_factor TO 1;
SET uxmpp.enable_local_execution TO ON;

CREATE SCHEMA foreign_tables_schema_mx;
SET search_path TO foreign_tables_schema_mx;


SET client_min_messages to ERROR;

-- ensure that coordinator is added to ux_dist_node
SELECT 1 FROM master_add_node('localhost', :MASTER_PORT, groupId => 0);

RESET client_min_messages;

-- test adding foreign table to metadata with the guc
SET uxmpp.use_uxmpp_managed_tables TO ON;
CREATE TABLE foreign_table_test (id integer NOT NULL, data text, a bigserial);
INSERT INTO foreign_table_test VALUES (1, 'text_test');
CREATE EXTENSION uxdb_fdw;
CREATE SERVER foreign_server
        FOREIGN DATA WRAPPER uxdb_fdw
        OPTIONS (host 'localhost', port :'MASTER_PORT', dbname 'REGRESSION');
CREATE USER MAPPING FOR CURRENT_USER
        SERVER foreign_server
        OPTIONS (user 'UXDB');
CREATE FOREIGN TABLE foreign_table (
        id integer NOT NULL,
        data text,
        a bigserial
)
        SERVER foreign_server
        OPTIONS (schema_name 'FOREIGN_TABLES_SCHEMA_MX', table_name 'FOREIGN_TABLE_TEST');

--verify
SELECT partmethod, repmodel FROM ux_dist_partition WHERE logicalrelid = 'FOREIGN_TABLE'::regclass ORDER BY logicalrelid;

CREATE TABLE parent_for_foreign_tables (
    project_id integer
) PARTITION BY HASH (project_id);

CREATE SERVER IF NOT EXISTS srv1 FOREIGN DATA WRAPPER uxdb_fdw OPTIONS (dbname 'REGRESSION', host 'localhost', port :'MASTER_PORT');
CREATE SERVER IF NOT EXISTS srv2 FOREIGN DATA WRAPPER uxdb_fdw OPTIONS (dbname 'REGRESSION', host 'localhost', port :'MASTER_PORT');
CREATE SERVER IF NOT EXISTS srv3 FOREIGN DATA WRAPPER uxdb_fdw OPTIONS (dbname 'REGRESSION', host 'localhost', port :'MASTER_PORT');

CREATE FOREIGN TABLE FOREIGN_PARTITION_1 PARTITION OF parent_for_foreign_tables FOR VALUES WITH (modulus 3, remainder 0) SERVER srv1 OPTIONS (table_name 'dummy');
CREATE FOREIGN TABLE FOREIGN_PARTITION_2 PARTITION OF parent_for_foreign_tables FOR VALUES WITH (modulus 3, remainder 1) SERVER srv2 OPTIONS (table_name 'dummy');
CREATE FOREIGN TABLE FOREIGN_PARTITION_3 PARTITION OF parent_for_foreign_tables FOR VALUES WITH (modulus 3, remainder 2) SERVER srv3 OPTIONS (table_name 'dummy');

SELECT partmethod, repmodel FROM ux_dist_partition
    WHERE logicalrelid IN ('PARENT_FOR_FOREIGN_TABLES'::regclass, 'FOREIGN_PARTITION_1'::regclass, 'FOREIGN_PARTITION_2'::regclass, 'FOREIGN_PARTITION_3'::regclass)
    ORDER BY logicalrelid;

ALTER FOREIGN TABLE foreign_table SET SCHEMA public;
ALTER FOREIGN TABLE public.foreign_table RENAME TO foreign_table_newname;
ALTER FOREIGN TABLE public.foreign_table_newname RENAME COLUMN id TO id_test;
ALTER FOREIGN TABLE public.foreign_table_newname ADD dummy_col bigint NOT NULL DEFAULT 1;
ALTER FOREIGN TABLE public.foreign_table_newname ALTER dummy_col DROP DEFAULT;
ALTER FOREIGN TABLE public.foreign_table_newname ALTER dummy_col SET DEFAULT 2;
ALTER FOREIGN TABLE public.foreign_table_newname ALTER dummy_col TYPE int;
ALTER TABLE foreign_table_test RENAME COLUMN id TO id_test;
ALTER TABLE foreign_table_test ADD dummy_col int NOT NULL DEFAULT 1;
INSERT INTO public.foreign_table_newname VALUES (2, 'test_2');
INSERT INTO foreign_table_test VALUES (3, 'test_3');

ALTER FOREIGN TABLE public.foreign_table_newname ADD CONSTRAINT check_c check(id_test < 1000);
ALTER FOREIGN TABLE public.foreign_table_newname DROP constraint check_c;

ALTER FOREIGN TABLE public.foreign_table_newname ADD CONSTRAINT check_c_2 check(id_test < 1000) NOVALIDATE;
ALTER FOREIGN TABLE public.foreign_table_newname ENABLE VALIDATE CONSTRAINT check_c_2;
ALTER FOREIGN TABLE public.foreign_table_newname DROP constraint IF EXISTS check_c_2;

-- trigger test
CREATE TABLE table42(value int);

CREATE FUNCTION insert_42() RETURNS trigger AS $insert_42$
BEGIN
    INSERT INTO table42 VALUES (42);
    RETURN NEW;
END;
$insert_42$ LANGUAGE pluxsql;

CREATE TRIGGER insert_42_trigger
AFTER DELETE ON public.foreign_table_newname
FOR EACH ROW EXECUTE FUNCTION insert_42();

-- do the same pattern from the workers as well
INSERT INTO public.foreign_table_newname VALUES (99, 'test_2');
delete from public.foreign_table_newname where id_test = 99;
select * from table42 ORDER BY VALUE;

-- disable trigger
alter foreign table public.foreign_table_newname disable trigger insert_42_trigger;
INSERT INTO public.foreign_table_newname VALUES (99, 'test_2');
delete from public.foreign_table_newname where id_test = 99;
-- should not insert again as trigger disabled
select * from table42 ORDER BY VALUE;

DROP TRIGGER insert_42_trigger ON public.foreign_table_newname;

-- should throw errors
select alter_table_set_access_method('PUBLIC.FOREIGN_TABLE_NEWNAME', 'COLUMNAR');
select alter_distributed_table('PUBLIC.FOREIGN_TABLE_NEWNAME', shard_count:=4);

ALTER FOREIGN TABLE public.foreign_table_newname OWNER TO ux_monitor;
SELECT RUN_COMMAND_ON_WORKERS($$select r.rolname from ux_roles r join ux_class c on r.oid=c.relowner where relname = 'FOREIGN_TABLE_NEWNAME';$$);
ALTER FOREIGN TABLE public.foreign_table_newname OWNER TO uxdb;
SELECT RUN_COMMAND_ON_WORKERS($$select r.rolname from ux_roles r join ux_class c on r.oid=c.relowner where relname = 'FOREIGN_TABLE_NEWNAME';$$);

\c - - - :WORKER_1_PORT
SET search_path TO foreign_tables_schema_mx;
SELECT * FROM public.foreign_table_newname ORDER BY id_test;
SELECT * FROM foreign_table_test ORDER BY id_test;
-- should error out
ALTER FOREIGN TABLE public.foreign_table_newname DROP COLUMN id;
SELECT partmethod, repmodel FROM ux_dist_partition
    WHERE logicalrelid IN ('PARENT_FOR_FOREIGN_TABLES'::regclass, 'FOREIGN_PARTITION_1'::regclass, 'FOREIGN_PARTITION_2'::regclass, 'FOREIGN_PARTITION_3'::regclass)
    ORDER BY logicalrelid;
\c - - - :MASTER_PORT
ALTER FOREIGN TABLE foreign_table_newname RENAME TO foreign_table;
SET search_path TO foreign_tables_schema_mx;
ALTER FOREIGN TABLE public.foreign_table SET SCHEMA foreign_tables_schema_mx;
ALTER FOREIGN TABLE IF EXISTS foreign_table RENAME COLUMN id_test TO id;
ALTER TABLE foreign_table_test RENAME COLUMN id_test TO id;
ALTER FOREIGN TABLE foreign_table DROP COLUMN id;
ALTER FOREIGN TABLE foreign_table DROP COLUMN dummy_col;
ALTER TABLE foreign_table_test DROP COLUMN dummy_col;
ALTER FOREIGN TABLE foreign_table OPTIONS (DROP schema_name, SET table_name 'NOTABLE');

SELECT RUN_COMMAND_ON_WORKERS($$SELECT f.ftoptions FROM ux_foreign_table f JOIN ux_class c ON f.ftrelid=c.oid WHERE c.relname = 'FOREIGN_TABLE';$$);

ALTER FOREIGN TABLE foreign_table OPTIONS (ADD schema_name 'FOREIGN_TABLES_SCHEMA_MX', SET table_name 'FOREIGN_TABLE_TEST');
SELECT * FROM foreign_table ORDER BY a;
-- test alter user mapping
ALTER USER MAPPING FOR uxdb SERVER foreign_server OPTIONS (SET user 'NONEXISTINIGUSER');
-- should fail
SELECT * FROM foreign_table ORDER BY a;
ALTER USER MAPPING FOR uxdb SERVER foreign_server OPTIONS (SET user 'UXDB');
-- test undistributing
DELETE FROM foreign_table;
SELECT UNDISTRIBUTE_TABLE('FOREIGN_TABLE');

-- both should error out
SELECT CREATE_DISTRIBUTED_TABLE('FOREIGN_TABLE','DATA');
SELECT CREATE_REFERENCE_TABLE('FOREIGN_TABLE');

INSERT INTO foreign_table_test VALUES (1, 'testt');
SELECT * FROM foreign_table ORDER BY a;
SELECT * FROM foreign_table_test ORDER BY a;

DROP TABLE parent_for_foreign_tables;

CREATE TABLE parent_for_foreign_tables (id integer NOT NULL, data text, a bigserial)
    PARTITION BY HASH (id);

CREATE FOREIGN TABLE FOREIGN_PARTITION_1 PARTITION OF parent_for_foreign_tables FOR VALUES WITH (modulus 3, remainder 0) SERVER srv1 OPTIONS (schema_name 'FOREIGN_TABLES_SCHEMA_MX', table_name 'FOREIGN_TABLE_TEST');
CREATE FOREIGN TABLE FOREIGN_PARTITION_2 PARTITION OF parent_for_foreign_tables FOR VALUES WITH (modulus 3, remainder 1) SERVER srv2 OPTIONS (schema_name 'FOREIGN_TABLES_SCHEMA_MX', table_name 'FOREIGN_TABLE_TEST');

SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('PARENT_FOR_FOREIGN_TABLES');

CREATE FOREIGN TABLE FOREIGN_PARTITION_3 PARTITION OF parent_for_foreign_tables FOR VALUES WITH (modulus 3, remainder 2) SERVER srv2 OPTIONS (schema_name 'FOREIGN_TABLES_SCHEMA_MX', table_name 'FOREIGN_TABLE_TEST');

SELECT partmethod, repmodel FROM ux_dist_partition
    WHERE logicalrelid IN ('PARENT_FOR_FOREIGN_TABLES'::regclass, 'FOREIGN_PARTITION_1'::regclass, 'FOREIGN_PARTITION_2'::regclass, 'FOREIGN_PARTITION_3'::regclass)
    ORDER BY logicalrelid;

CREATE USER MAPPING FOR CURRENT_USER
        SERVER srv1
        OPTIONS (user 'UXDB');
CREATE USER MAPPING FOR CURRENT_USER
        SERVER srv2
        OPTIONS (user 'UXDB');

SELECT * FROM parent_for_foreign_tables ORDER BY id;
SELECT * FROM FOREIGN_PARTITION_1 ORDER BY id;
SELECT * FROM FOREIGN_PARTITION_2 ORDER BY id;
SELECT * FROM FOREIGN_PARTITION_3 ORDER BY id;

\c - - - :WORKER_1_PORT
SET search_path TO foreign_tables_schema_mx;
SELECT partmethod, repmodel FROM ux_dist_partition
    WHERE logicalrelid IN ('PARENT_FOR_FOREIGN_TABLES'::regclass, 'FOREIGN_PARTITION_1'::regclass, 'FOREIGN_PARTITION_2'::regclass, 'FOREIGN_PARTITION_3'::regclass)
    ORDER BY logicalrelid;

SELECT * FROM parent_for_foreign_tables ORDER BY id;
SELECT * FROM FOREIGN_PARTITION_1 ORDER BY id;
SELECT * FROM FOREIGN_PARTITION_2 ORDER BY id;
SELECT * FROM FOREIGN_PARTITION_3 ORDER BY id;
\c - - - :MASTER_PORT

SET search_path TO foreign_tables_schema_mx;
--verify
SELECT partmethod, repmodel FROM ux_dist_partition WHERE logicalrelid = 'FOREIGN_TABLE'::regclass ORDER BY logicalrelid;

CREATE SERVER foreign_server_local
        FOREIGN DATA WRAPPER uxdb_fdw
        OPTIONS (host 'localhost', port :'MASTER_PORT', dbname 'REGRESSION');
CREATE USER MAPPING FOR CURRENT_USER
        SERVER foreign_server_local
        OPTIONS (user 'UXDB');
CREATE FOREIGN TABLE foreign_table_local (
        id integer NOT NULL,
        data text
)
        SERVER foreign_server_local
        OPTIONS (schema_name 'FOREIGN_TABLES_SCHEMA_MX', table_name 'FOREIGN_TABLE_TEST');

CREATE TABLE dist_tbl(a int);
INSERT INTO dist_tbl VALUES (1);
SELECT CREATE_DISTRIBUTED_TABLE('DIST_TBL','A');
SELECT * FROM dist_tbl d JOIN foreign_table_local f ON d.a=f.id ORDER BY f.id;

CREATE TABLE ref_tbl(a int);
INSERT INTO ref_tbl VALUES (1);
SELECT CREATE_REFERENCE_TABLE('REF_TBL');
SELECT * FROM ref_tbl d JOIN foreign_table_local f ON d.a=f.id ORDER BY f.id;

SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('FOREIGN_TABLE_LOCAL');

\c - - - :WORKER_1_PORT
SET search_path TO foreign_tables_schema_mx;
SELECT * FROM dist_tbl d JOIN foreign_table_local f ON d.a=f.id ORDER BY f.id;
SELECT * FROM ref_tbl d JOIN foreign_table_local f ON d.a=f.id ORDER BY f.id;
\c - - - :MASTER_PORT

SET search_path TO foreign_tables_schema_mx;

CREATE FOREIGN TABLE foreign_table_local_fails (
        id integer NOT NULL,
        data text
)
        SERVER foreign_server_local
        OPTIONS (schema_name 'FOREIGN_TABLES_SCHEMA_MX');

-- should error out because doesn't have a table_name field
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('FOREIGN_TABLE_LOCAL_FAILS');

-- should work since it has a table_name
ALTER FOREIGN TABLE foreign_table_local_fails OPTIONS (table_name 'FOREIGN_TABLE_TEST');
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('FOREIGN_TABLE_LOCAL_FAILS');

INSERT INTO foreign_table_test VALUES (1, 'test');

SELECT UNDISTRIBUTE_TABLE('FOREIGN_TABLE_LOCAL_FAILS');

DROP FOREIGN TABLE foreign_table_local;

-- disallow dropping table_name when foreign table is in metadata
CREATE TABLE table_name_drop(id int);
CREATE FOREIGN TABLE foreign_table_name_drop_fails (
        id INT
)
        SERVER foreign_server_local
        OPTIONS (schema_name 'FOREIGN_TABLES_SCHEMA_MX', table_name 'TABLE_NAME_DROP');

SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('FOREIGN_TABLE_NAME_DROP_FAILS');

-- table_name option is already added
ALTER FOREIGN TABLE foreign_table_name_drop_fails OPTIONS (ADD table_name 'TABLE_NAME_DROP');

-- throw error if user tries to drop table_name option from a foreign table inside metadata
ALTER FOREIGN TABLE foreign_table_name_drop_fails OPTIONS (DROP table_name);

-- case sensitive option name
ALTER FOREIGN TABLE foreign_table_name_drop_fails OPTIONS (DROP Table_Name);

-- other options are allowed to drop
ALTER FOREIGN TABLE foreign_table_name_drop_fails OPTIONS (DROP schema_name);

CREATE FOREIGN TABLE foreign_table_name_drop (
        id INT
)
        SERVER foreign_server_local
        OPTIONS (schema_name 'FOREIGN_TABLES_SCHEMA_MX', table_name 'TABLE_NAME_DROP');

-- user can drop table_option if foreign table is not in metadata
ALTER FOREIGN TABLE foreign_table_name_drop OPTIONS (DROP table_name);

-- we should not intercept data wrappers other than uxdb_fdw
CREATE EXTENSION file_fdw;

-- remove validator method to add table_name option; otherwise, table_name option is not allowed
SELECT result FROM run_command_on_all_nodes('ALTER FOREIGN DATA WRAPPER file_fdw NO VALIDATOR');

CREATE SERVER uxmpptest FOREIGN DATA WRAPPER file_fdw;

\copy (select i from generate_series(0,100)i) to '/tmp/test_file_fdw.data';
CREATE FOREIGN TABLE uxmpptest_filefdw (
        data text
)
        SERVER uxmpptest
        OPTIONS ( filename '/tmp/test_file_fdw.data');


-- add non-uxdb_fdw table into metadata even if it does not have table_name option
SELECT UXMPP_ADD_LOCAL_TABLE_TO_METADATA('UXMPPTEST_FILEFDW');

ALTER FOREIGN TABLE uxmpptest_filefdw OPTIONS (ADD table_name 'UNUSED_TABLE_NAME_OPTION');

-- drop table_name option of non-uxdb_fdw table even if it is inside metadata
ALTER FOREIGN TABLE uxmpptest_filefdw OPTIONS (DROP table_name);


-- cleanup at exit
set client_min_messages to error;
DROP SCHEMA foreign_tables_schema_mx CASCADE;
