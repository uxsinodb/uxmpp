--
-- Hide shard names on MX worker nodes
--

ALTER SEQUENCE ux_catalog.ux_dist_shardid_seq RESTART 1130000;


-- make sure that the signature of the UXMPP_TABLE_IS_VISIBLE
-- and UX_TABLE_IS_VISIBLE are the same since the logic
-- relies on that
SELECT
	proname, proisstrict, proretset, provolatile,
	proparallel, pronargs, pronargdefaults ,prorettype,
	proargtypes, proacl
FROM
	ux_proc
WHERE
	proname LIKE '%TABLE_IS_VISIBLE%'
ORDER BY 1;

CREATE SCHEMA MX_HIDE_SHARD_NAMES;
SET search_path TO 'MX_HIDE_SHARD_NAMES';

SET uxmpp.shard_count TO 4;
SET uxmpp.shard_replication_factor TO 1;
SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_1_PORT);
SELECT START_METADATA_SYNC_TO_NODE('localhost', :WORKER_2_PORT);

CREATE TABLE test_table(id int, time date);
SELECT CREATE_DISTRIBUTED_TABLE('TEST_TABLE', 'ID');

-- first show that the views does not show
-- any shards on the coordinator as expected
SELECT * FROM uxmpp_shards_on_worker WHERE "SCHEMA" = 'MX_HIDE_SHARD_NAMES';
SELECT * FROM uxmpp_shard_indexes_on_worker WHERE "SCHEMA" = 'MX_HIDE_SHARD_NAMES';

-- now show that we see the shards, but not the
-- indexes as there are no indexes
\c uxsinodb://UXDB@localhost::WORKER_1_PORT/REGRESSION?application_name=uxsql
SET search_path TO 'MX_HIDE_SHARD_NAMES';
SELECT * FROM uxmpp_shards_on_worker WHERE "SCHEMA" = 'MX_HIDE_SHARD_NAMES' ORDER BY 2;
SELECT * FROM uxmpp_shard_indexes_on_worker WHERE "SCHEMA" = 'MX_HIDE_SHARD_NAMES' ORDER BY 2;

-- make sure that ux_class queries do not get blocked on table locks
begin;
SET LOCAL uxmpp.enable_ddl_propagation TO OFF;
lock table test_table in access exclusive mode;

prepare transaction 'take-aggressive-lock';

-- shards are hidden when using uxsql as application_name
SELECT relname FROM ux_catalog.ux_class WHERE relnamespace = 'MX_HIDE_SHARD_NAMES'::regnamespace ORDER BY relname;

commit prepared 'take-aggressive-lock';

-- now create an index
\c - - - :MASTER_PORT
SET search_path TO 'MX_HIDE_SHARD_NAMES';
CREATE INDEX test_index ON MX_HIDE_SHARD_NAMES.test_table(id);

-- now show that we see the shards, and the
-- indexes as well
\c uxsinodb://UXDB@localhost::WORKER_1_PORT/REGRESSION?application_name=uxsql
SET search_path TO 'MX_HIDE_SHARD_NAMES';
SELECT * FROM uxmpp_shards_on_worker WHERE "SCHEMA" = 'MX_HIDE_SHARD_NAMES' ORDER BY 2;
SELECT * FROM uxmpp_shard_indexes_on_worker WHERE "SCHEMA" = 'MX_HIDE_SHARD_NAMES' ORDER BY 2;

-- shards are hidden when using uxsql as application_name
SELECT relname FROM ux_catalog.ux_class WHERE relnamespace = 'MX_HIDE_SHARD_NAMES'::regnamespace ORDER BY relname;

-- changing application_name reveals the shards
SET application_name TO 'ux_regress';
SELECT relname FROM ux_catalog.ux_class WHERE relnamespace = 'MX_HIDE_SHARD_NAMES'::regnamespace ORDER BY relname;
RESET application_name;

-- shards are hidden again after GUCs are reset
SELECT relname FROM ux_catalog.ux_class WHERE relnamespace = 'MX_HIDE_SHARD_NAMES'::regnamespace ORDER BY relname;

-- changing application_name in transaction reveals the shards
BEGIN;
SET LOCAL application_name TO 'ux_regress';
SELECT relname FROM ux_catalog.ux_class WHERE relnamespace = 'MX_HIDE_SHARD_NAMES'::regnamespace ORDER BY relname;
ROLLBACK;

-- shards are hidden again after GUCs are reset
SELECT relname FROM ux_catalog.ux_class WHERE relnamespace = 'MX_HIDE_SHARD_NAMES'::regnamespace ORDER BY relname;

-- now with session-level GUC, but ROLLBACK;
BEGIN;
SET application_name TO 'ux_regress';
ROLLBACK;

-- shards are hidden again after GUCs are reset
SELECT relname FROM ux_catalog.ux_class WHERE relnamespace = 'MX_HIDE_SHARD_NAMES'::regnamespace ORDER BY relname;

-- we should hide correctly based on application_name with savepoints
BEGIN;
SAVEPOINT s1;
SET application_name TO 'ux_regress';
-- changing application_name reveals the shards
SELECT relname FROM ux_catalog.ux_class WHERE relnamespace = 'MX_HIDE_SHARD_NAMES'::regnamespace ORDER BY relname;
ROLLBACK TO SAVEPOINT s1;
-- shards are hidden again after GUCs are reset
SELECT relname FROM ux_catalog.ux_class WHERE relnamespace = 'MX_HIDE_SHARD_NAMES'::regnamespace ORDER BY relname;
ROLLBACK;

-- changing uxmpp.show_shards_for_app_name_prefix reveals the shards
BEGIN;
SET LOCAL uxmpp.show_shards_for_app_name_prefixes TO 'uxsql';
SELECT relname FROM ux_catalog.ux_class WHERE relnamespace = 'MX_HIDE_SHARD_NAMES'::regnamespace ORDER BY relname;
ROLLBACK;

-- shards are hidden again after GUCs are reset
SELECT relname FROM ux_catalog.ux_class WHERE relnamespace = 'MX_HIDE_SHARD_NAMES'::regnamespace ORDER BY relname;

-- we should be able to select from the shards directly if we
-- know the name of the tables
SELECT count(*) FROM test_table_1130000;

-- shards on the search_path still match UX_TABLE_IS_VISIBLE
SELECT UX_TABLE_IS_VISIBLE('TEST_TABLE_1130000'::regclass);

-- shards on the search_path do not match UXMPP_TABLE_IS_VISIBLE
SELECT UXMPP_TABLE_IS_VISIBLE('TEST_TABLE_1130000'::regclass);

\c - - - :MASTER_PORT
-- make sure that we're resilient to the edge cases
-- such that the table name includes the shard number
SET search_path TO 'MX_HIDE_SHARD_NAMES';
SET uxmpp.shard_count TO 4;
SET uxmpp.shard_replication_factor TO 1;

-- not existing shard ids appended to the distributed table name
CREATE TABLE test_table_102008(id int, time date);
SELECT CREATE_DISTRIBUTED_TABLE('TEST_TABLE_102008', 'ID');

\c - - - :WORKER_1_PORT
SET search_path TO 'MX_HIDE_SHARD_NAMES';

-- existing shard ids appended to a local table name
-- note that we cannot create a distributed or local table
-- with the same name since a table with the same
-- name already exists :)
CREATE TABLE test_table_2_1130000(id int, time date);

SELECT * FROM uxmpp_shards_on_worker WHERE "SCHEMA" = 'MX_HIDE_SHARD_NAMES' ORDER BY 2;

\d

\c - - - :MASTER_PORT
-- make sure that don't mess up with schemas
CREATE SCHEMA MX_HIDE_SHARD_NAMES_2;
SET search_path TO 'MX_HIDE_SHARD_NAMES_2';
SET uxmpp.shard_count TO 4;
SET uxmpp.shard_replication_factor TO 1;
CREATE TABLE test_table(id int, time date);
SELECT CREATE_DISTRIBUTED_TABLE('TEST_TABLE', 'ID');
CREATE INDEX test_index ON MX_HIDE_SHARD_NAMES_2.test_table(id);

\c - - - :WORKER_1_PORT
SET search_path TO 'MX_HIDE_SHARD_NAMES';
SELECT * FROM uxmpp_shards_on_worker WHERE "SCHEMA" = 'MX_HIDE_SHARD_NAMES' ORDER BY 2;
SELECT * FROM uxmpp_shard_indexes_on_worker WHERE "SCHEMA" = 'MX_HIDE_SHARD_NAMES' ORDER BY 2;
SELECT * FROM uxmpp_shards_on_worker WHERE "SCHEMA" = 'MX_HIDE_SHARD_NAMES_2' ORDER BY 2;
SELECT * FROM uxmpp_shard_indexes_on_worker WHERE "SCHEMA" = 'MX_HIDE_SHARD_NAMES_2' ORDER BY 2;

-- now try very long table names
\c - - - :MASTER_PORT

SET uxmpp.shard_count TO 4;
SET uxmpp.shard_replication_factor TO 1;

CREATE SCHEMA MX_HIDE_SHARD_NAMES_3;
SET search_path TO 'MX_HIDE_SHARD_NAMES_3';

-- Verify that a table name > 56 characters handled properly.
CREATE TABLE too_long_12345678901234567890123456789012345678901234567890 (
        col1 integer not null,
        col2 integer not null);
SELECT CREATE_DISTRIBUTED_TABLE('TOO_LONG_12345678901234567890123456789012345678901234567890', 'COL1');

\c - - - :WORKER_1_PORT
SET search_path TO 'MX_HIDE_SHARD_NAMES_3';
SELECT * FROM uxmpp_shards_on_worker WHERE "SCHEMA" = 'MX_HIDE_SHARD_NAMES_3' ORDER BY 2;
\dt



-- now try weird schema names
\c - - - :MASTER_PORT

SET uxmpp.shard_count TO 4;
SET uxmpp.shard_replication_factor TO 1;

CREATE SCHEMA "CiTuS.TeeN";
SET search_path TO "CiTuS.TeeN";

CREATE TABLE "TeeNTabLE.1!?!"(id int, "TeNANt_Id" int);

CREATE INDEX "MyTenantIndex" ON  "CiTuS.TeeN"."TeeNTabLE.1!?!"("TeNANt_Id");
-- create distributed table with weird names
SELECT CREATE_DISTRIBUTED_TABLE('"CiTuS.TeeN"."TeeNTabLE.1!?!"', 'TeNANt_Id');

\c - - - :WORKER_1_PORT
SET search_path TO "CiTuS.TeeN";
SELECT * FROM uxmpp_shards_on_worker WHERE "SCHEMA" = 'CiTuS.TeeN' ORDER BY 2;
SELECT * FROM uxmpp_shard_indexes_on_worker WHERE "SCHEMA" = 'CiTuS.TeeN' ORDER BY 2;

\d
\di


\c - - - :WORKER_1_PORT
-- re-connect to the worker node and show that only
-- client backends can filter shards
SET search_path TO "CiTuS.TeeN";

-- Create the necessary test utility function
SET uxmpp.enable_metadata_sync TO off;
CREATE OR REPLACE FUNCTION SET_BACKEND_TYPE(backend_type int)
    RETURNS void
    LANGUAGE C STRICT
    AS 'uxmpp';
RESET uxmpp.enable_metadata_sync;

-- the shards and indexes do not show up
SELECT relname FROM ux_catalog.ux_class WHERE relkind != 'S' and relnamespace = 'MX_HIDE_SHARD_NAMES'::regnamespace ORDER BY relname;

-- say, we set it to bgworker
-- the shards and indexes do not show up
SELECT SET_BACKEND_TYPE(4);
SELECT relname FROM ux_catalog.ux_class WHERE relkind != 'S' and relnamespace = 'MX_HIDE_SHARD_NAMES'::regnamespace ORDER BY relname;

-- or, we set it to walsender
-- the shards and indexes do show up
SELECT SET_BACKEND_TYPE(9);
SELECT relname FROM ux_catalog.ux_class WHERE relkind != 'S' and relnamespace = 'MX_HIDE_SHARD_NAMES'::regnamespace ORDER BY relname;

-- but, client backends to see the shards
SELECT SET_BACKEND_TYPE(3);
SELECT relname FROM ux_catalog.ux_class WHERE relkind != 'S' and relnamespace = 'MX_HIDE_SHARD_NAMES'::regnamespace ORDER BY relname;


-- clean-up
\c - - - :MASTER_PORT

-- show that common uxsql functions do not show shards
-- including the ones that are not in the current schema
SET search_path TO 'MX_HIDE_SHARD_NAMES';
\d
\di

DROP SCHEMA MX_HIDE_SHARD_NAMES CASCADE;
DROP SCHEMA MX_HIDE_SHARD_NAMES_2 CASCADE;
DROP SCHEMA MX_HIDE_SHARD_NAMES_3 CASCADE;
DROP SCHEMA "CiTuS.TeeN" CASCADE;
