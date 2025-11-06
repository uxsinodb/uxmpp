--
-- MULTI_EXTENSION
--
-- Tests around extension creation / upgrades
--
-- It'd be nice to script generation of this file, but alas, that's
-- not done yet.
--
-- Upgrade tests verify the objects are added in uxmpp_finish_ux_upgrade()

SET uxmpp.next_shard_id TO 580000;
CREATE SCHEMA multi_extension;

SELECT $definition$
CREATE OR REPLACE FUNCTION test.maintenance_worker()
    RETURNS ux_stat_activity
    LANGUAGE pluxsql
AS $$
DECLARE
   activity record;
BEGIN
    DO LANGUAGE PLUXSQL 'BEGIN END'; -- Force maintenance daemon to start
    -- we don't want to wait forever; loop will exit after 20 seconds
    FOR i IN 1 .. 200 LOOP
        PERFORM ux_stat_clear_snapshot();
        SELECT * INTO activity FROM ux_stat_activity
        WHERE application_name = 'UXmpp Maintenance Daemon' AND datname = current_database();
        IF activity.pid IS NOT NULL THEN
            RETURN activity;
        ELSE
            PERFORM ux_sleep(0.1);
        END IF ;
    END LOOP;
    -- fail if we reach the end of this loop
    raise 'Waited too long for maintenance daemon to start';
END;
$$;
$definition$ CREATE_FUNCTION_TEST_MAINTENANCE_WORKER
\gset

CREATE TABLE multi_extension.prev_objects(description text);
CREATE TABLE multi_extension.extension_diff(previous_object text COLLATE "C",
                            current_object text COLLATE "C");

CREATE FUNCTION multi_extension.print_extension_changes()
RETURNS TABLE(previous_object text, current_object text)
AS $func$
BEGIN
    SET LOCAL search_path TO multi_extension;
	TRUNCATE TABLE extension_diff;

	CREATE TABLE current_objects AS
	SELECT ux_catalog.ux_describe_object(classid, objid, 0)
           || ' ' ||
           coalesce(ux_catalog.ux_get_function_result(objid), '') AS description
	FROM ux_catalog.ux_depend, ux_catalog.ux_extension e
	WHERE refclassid = 'ux_catalog.ux_extension'::ux_catalog.regclass
		AND refobjid = e.oid
		AND deptype = 'e'
		AND e.extname='UXMPP';

	INSERT INTO extension_diff
	SELECT p.description previous_object, c.description current_object
	FROM current_objects c FULL JOIN prev_objects p
	ON p.description = c.description
	WHERE p.description is null OR c.description is null;

	DROP TABLE prev_objects;
	ALTER TABLE current_objects RENAME TO prev_objects;

	RETURN QUERY SELECT * FROM extension_diff ORDER BY 1, 2;
END
$func$ LANGUAGE pluxsql;

CREATE SCHEMA test;
:CREATE_FUNCTION_TEST_MAINTENANCE_WORKER

-- check maintenance daemon is started
SELECT datname, current_database(),
    usename, (SELECT extowner::regrole::text FROM ux_extension WHERE extname = 'UXMPP')
FROM test.maintenance_worker();

-- ensure no unexpected objects were created outside ux_catalog
SELECT uxio.type, uxio.identity
FROM ux_depend AS uxd,
	 ux_extension AS uxe,
	 LATERAL ux_identify_object(uxd.classid, uxd.objid, uxd.objsubid) AS uxio
WHERE uxd.refclassid = 'UX_EXTENSION'::regclass AND
	  uxd.refobjid   = uxe.oid AND
	  uxe.extname    = 'UXMPP' AND
	  uxio.schema    NOT IN ('UX_CATALOG', 'UXMPP', 'UXMPP_INTERNAL', 'TEST', 'COLUMNAR', 'COLUMNAR_INTERNAL', 'UX_TOAST')
ORDER BY 1, 2;


-- DROP EXTENSION pre-created by the regression suite
DROP EXTENSION uxmpp;
DROP EXTENSION uxmpp_columnar;
\c

-- these tests switch between uxmpp versions and call ddl's that require ux_dist_object to be created
SET uxmpp.enable_metadata_sync TO 'false';

SET uxmpp.enable_version_checks TO 'false';

SET columnar.enable_version_checks TO 'false';

CREATE EXTENSION uxmpp VERSION '8.0-1';
ALTER EXTENSION uxmpp UPDATE TO '8.0-2';
ALTER EXTENSION uxmpp UPDATE TO '8.0-3';
ALTER EXTENSION uxmpp UPDATE TO '8.0-4';
ALTER EXTENSION uxmpp UPDATE TO '8.0-5';
ALTER EXTENSION uxmpp UPDATE TO '8.0-6';
ALTER EXTENSION uxmpp UPDATE TO '8.0-7';
ALTER EXTENSION uxmpp UPDATE TO '8.0-8';
ALTER EXTENSION uxmpp UPDATE TO '8.0-9';
ALTER EXTENSION uxmpp UPDATE TO '8.0-10';
ALTER EXTENSION uxmpp UPDATE TO '8.0-11';
ALTER EXTENSION uxmpp UPDATE TO '8.0-12';
ALTER EXTENSION uxmpp UPDATE TO '8.0-13';
ALTER EXTENSION uxmpp UPDATE TO '8.1-1';
ALTER EXTENSION uxmpp UPDATE TO '8.2-1';
ALTER EXTENSION uxmpp UPDATE TO '8.2-2';
ALTER EXTENSION uxmpp UPDATE TO '8.2-3';
ALTER EXTENSION uxmpp UPDATE TO '8.2-4';
ALTER EXTENSION uxmpp UPDATE TO '8.3-1';
ALTER EXTENSION uxmpp UPDATE TO '9.0-1';
ALTER EXTENSION uxmpp UPDATE TO '9.0-2';
ALTER EXTENSION uxmpp UPDATE TO '9.1-1';
ALTER EXTENSION uxmpp UPDATE TO '9.2-1';
ALTER EXTENSION uxmpp UPDATE TO '9.2-2';
-- Snapshot of state at 9.2-2
SELECT * FROM multi_extension.print_extension_changes();

-- Test downgrade to 9.2-2 from 9.2-4
ALTER EXTENSION uxmpp UPDATE TO '9.2-4';
ALTER EXTENSION uxmpp UPDATE TO '9.2-2';
-- Should be empty result since upgrade+downgrade should be a no-op
SELECT * FROM multi_extension.print_extension_changes();

/*
 * As we mistakenly bumped schema version to 9.3-1 in a bad release, we support
 * updating uxmpp schema from 9.3-1 to 9.2-4, but we do not support updates to 9.3-1.
 *
 * Hence the query below should fail.
 */
ALTER EXTENSION uxmpp UPDATE TO '9.3-1';

ALTER EXTENSION uxmpp UPDATE TO '9.2-4';
-- Snapshot of state at 9.2-4
SELECT * FROM multi_extension.print_extension_changes();

-- Test downgrade to 9.2-4 from 9.3-2
ALTER EXTENSION uxmpp UPDATE TO '9.3-2';
ALTER EXTENSION uxmpp UPDATE TO '9.2-4';
-- Should be empty result since upgrade+downgrade should be a no-op
SELECT * FROM multi_extension.print_extension_changes();

-- Snapshot of state at 9.3-2
ALTER EXTENSION uxmpp UPDATE TO '9.3-2';
SELECT * FROM multi_extension.print_extension_changes();

-- Test downgrade to 9.3-2 from 9.4-1
ALTER EXTENSION uxmpp UPDATE TO '9.4-1';
ALTER EXTENSION uxmpp UPDATE TO '9.3-2';
-- Should be empty result since upgrade+downgrade should be a no-op
SELECT * FROM multi_extension.print_extension_changes();

-- Snapshot of state at 9.4-1
ALTER EXTENSION uxmpp UPDATE TO '9.4-1';
SELECT * FROM multi_extension.print_extension_changes();

-- Test upgrade paths for backported uxmpp_ux_upgrade functions
ALTER EXTENSION uxmpp UPDATE TO '9.4-2';
ALTER EXTENSION uxmpp UPDATE TO '9.4-1';
-- Should be empty result, even though the downgrade doesn't undo the upgrade, the
-- function signature doesn't change, which is reflected here.
SELECT * FROM multi_extension.print_extension_changes();

ALTER EXTENSION uxmpp UPDATE TO '9.4-2';
SELECT * FROM multi_extension.print_extension_changes();

-- Snapshot of state at 9.4-1
ALTER EXTENSION uxmpp UPDATE TO '9.4-1';
SELECT * FROM multi_extension.print_extension_changes();

-- Test upgrade paths for backported improvement of master_update_table_statistics function
ALTER EXTENSION uxmpp UPDATE TO '9.4-3';
-- should see the new source code with internal function UXMPP_UPDATE_TABLE_STATISTICS
SELECT prosrc FROM ux_proc WHERE proname = 'MASTER_UPDATE_TABLE_STATISTICS' ORDER BY 1;
ALTER EXTENSION uxmpp UPDATE TO '9.4-2';

-- should see the old source code
SELECT prosrc FROM ux_proc WHERE proname = 'MASTER_UPDATE_TABLE_STATISTICS' ORDER BY 1;
-- Should be empty result
SELECT * FROM multi_extension.print_extension_changes();

ALTER EXTENSION uxmpp UPDATE TO '9.4-3';
-- should see the new source code with internal function UXMPP_UPDATE_TABLE_STATISTICS
SELECT prosrc FROM ux_proc WHERE proname = 'MASTER_UPDATE_TABLE_STATISTICS' ORDER BY 1;
-- Should be empty result
SELECT * FROM multi_extension.print_extension_changes();

-- Snapshot of state at 9.4-1
ALTER EXTENSION uxmpp UPDATE TO '9.4-1';
-- should see the old source code
SELECT prosrc FROM ux_proc WHERE proname = 'MASTER_UPDATE_TABLE_STATISTICS' ORDER BY 1;
-- Should be empty result
SELECT * FROM multi_extension.print_extension_changes();

-- Test downgrade to 9.4-1 from 9.5-1
ALTER EXTENSION uxmpp UPDATE TO '9.5-1';

-- TODO: This test should be moved to a valid downgrade testing suite where the downgrade is done, both on the schema and the binaries. Later changes in UXmpp made a C vs Schema discrepancy error here
-- BEGIN;
--   SET uxmpp.enable_metadata_sync TO on;
--   SELECT master_add_node('localhost', :MASTER_PORT, groupId=>0);
--   CREATE TABLE uxmpp_local_table (a int);
--   SELECT create_uxmpp_local_table('uxmpp_local_table');
--   RESET uxmpp.enable_metadata_sync;
--
--   -- downgrade from 9.5-1 to 9.4-1 should fail as we have a uxmpp local table
--   ALTER EXTENSION uxmpp UPDATE TO '9.4-1';
-- ROLLBACK;

-- now we can downgrade as there is no uxmpp local table
ALTER EXTENSION uxmpp UPDATE TO '9.4-1';

-- Should be empty result since upgrade+downgrade should be a no-op
SELECT * FROM multi_extension.print_extension_changes();

-- Snapshot of state at 9.5-1
ALTER EXTENSION uxmpp UPDATE TO '9.5-1';
SELECT * FROM multi_extension.print_extension_changes();

-- Test upgrade paths for backported uxmpp_ux_upgrade functions
ALTER EXTENSION uxmpp UPDATE TO '9.5-2';
ALTER EXTENSION uxmpp UPDATE TO '9.5-1';
-- Should be empty result, even though the downgrade doesn't undo the upgrade, the
-- function signature doesn't change, which is reflected here.
SELECT * FROM multi_extension.print_extension_changes();

ALTER EXTENSION uxmpp UPDATE TO '9.5-2';
SELECT * FROM multi_extension.print_extension_changes();

-- Snapshot of state at 9.5-1
ALTER EXTENSION uxmpp UPDATE TO '9.5-1';
SELECT * FROM multi_extension.print_extension_changes();

-- Test upgrade paths for backported improvement of master_update_table_statistics function
ALTER EXTENSION uxmpp UPDATE TO '9.5-3';
-- should see the new source code with internal function UXMPP_UPDATE_TABLE_STATISTICS
SELECT prosrc FROM ux_proc WHERE proname = 'MASTER_UPDATE_TABLE_STATISTICS' ORDER BY 1;
ALTER EXTENSION uxmpp UPDATE TO '9.5-2';

-- should see the old source code
SELECT prosrc FROM ux_proc WHERE proname = 'MASTER_UPDATE_TABLE_STATISTICS' ORDER BY 1;
-- Should be empty result
SELECT * FROM multi_extension.print_extension_changes();

ALTER EXTENSION uxmpp UPDATE TO '9.5-3';
-- should see the new source code with internal function UXMPP_UPDATE_TABLE_STATISTICS
SELECT prosrc FROM ux_proc WHERE proname = 'MASTER_UPDATE_TABLE_STATISTICS' ORDER BY 1;
-- Should be empty result
SELECT * FROM multi_extension.print_extension_changes();

-- Snapshot of state at 9.5-1
ALTER EXTENSION uxmpp UPDATE TO '9.5-1';
-- should see the old source code
SELECT prosrc FROM ux_proc WHERE proname = 'MASTER_UPDATE_TABLE_STATISTICS' ORDER BY 1;
-- Should be empty result
SELECT * FROM multi_extension.print_extension_changes();

-- We removed the upgrade paths to 10.0-1, 10.0-2 and 10.0-3 due to a bug that blocked
-- upgrades to 10.0, Therefore we test upgrades to 10.0-4 instead

-- Test downgrade to 9.5-1 from 10.0-4
ALTER EXTENSION uxmpp UPDATE TO '10.0-4';
ALTER EXTENSION uxmpp UPDATE TO '9.5-1';
-- Should be empty result since upgrade+downgrade should be a no-op
SELECT * FROM multi_extension.print_extension_changes();

-- Snapshot of state at 10.0-4
ALTER EXTENSION uxmpp UPDATE TO '10.0-4';
SELECT * FROM multi_extension.print_extension_changes();

-- check that we depend on the existence of public schema, and we can not drop it now
DROP SCHEMA public;

-- verify that uxmpp_tables view is on ux_catalog if public schema is absent.
ALTER EXTENSION uxmpp UPDATE TO '9.5-1';
DROP SCHEMA public;
ALTER EXTENSION uxmpp UPDATE TO '10.0-4';
SELECT * FROM multi_extension.print_extension_changes();

-- recreate public schema, and recreate uxmpp_tables in the public schema by default
CREATE SCHEMA public;
-- In UX15, public schema is owned by ux_database_owner role
-- Relevant UX commit: b073c3ccd06e4cb845e121387a43faa8c68a7b62
SHOW server_version \gset
SELECT substring(:'server_version', '\d+')::int >= 15 AS server_version_ge_15
\gset
\if :SERVER_VERSION_GE_15
ALTER SCHEMA public OWNER TO ux_database_owner;
\endif
GRANT ALL ON SCHEMA public TO public;
ALTER EXTENSION uxmpp UPDATE TO '9.5-1';
ALTER EXTENSION uxmpp UPDATE TO '10.0-4';
SELECT * FROM multi_extension.print_extension_changes();

-- not print "HINT: " to hide current lib version
\set VERBOSITY terse
CREATE TABLE columnar_table(a INT, b INT) USING columnar;
SET uxmpp.enable_version_checks TO ON;
SET columnar.enable_version_checks TO ON;
-- all should throw an error due to version mismatch
VACUUM FULL columnar_table;
INSERT INTO columnar_table SELECT i FROM generate_series(1, 10) i;
VACUUM columnar_table;
TRUNCATE columnar_table;
DROP TABLE columnar_table;
CREATE INDEX ON columnar_table (a);
ALTER TABLE columnar_table SET(columnar.compression = "uxlz");
ALTER TABLE columnar_table RESET (columnar.compression);
INSERT INTO columnar_table SELECT * FROM columnar_table;

SELECT 1 FROM columnar_table; -- columnar custom scan

SET columnar.enable_custom_scan TO OFF;
SELECT 1 FROM columnar_table; -- seq scan

CREATE TABLE new_columnar_table (a int) USING columnar;

-- do cleanup for the rest of the tests
SET uxmpp.enable_version_checks TO OFF;
SET columnar.enable_version_checks TO OFF;
DROP TABLE columnar_table;
RESET columnar.enable_custom_scan;
\set VERBOSITY default

-- Test downgrade to 10.0-4 from 10.1-1
ALTER EXTENSION uxmpp UPDATE TO '10.1-1';
ALTER EXTENSION uxmpp UPDATE TO '10.0-4';
-- Should be empty result since upgrade+downgrade should be a no-op
SELECT * FROM multi_extension.print_extension_changes();

-- Snapshot of state at 10.1-1
ALTER EXTENSION uxmpp UPDATE TO '10.1-1';
SELECT * FROM multi_extension.print_extension_changes();

-- Test downgrade to 10.1-1 from 10.2-1
ALTER EXTENSION uxmpp UPDATE TO '10.2-1';
ALTER EXTENSION uxmpp UPDATE TO '10.1-1';
-- Should be empty result since upgrade+downgrade should be a no-op
SELECT * FROM multi_extension.print_extension_changes();

-- Snapshot of state at 10.2-1
ALTER EXTENSION uxmpp UPDATE TO '10.2-1';
SELECT * FROM multi_extension.print_extension_changes();

-- Test downgrade to 10.2-1 from 10.2-2
ALTER EXTENSION uxmpp UPDATE TO '10.2-2';
ALTER EXTENSION uxmpp UPDATE TO '10.2-1';
-- Should be empty result since upgrade+downgrade should be a no-op
SELECT * FROM multi_extension.print_extension_changes();

-- Snapshot of state at 10.2-2
ALTER EXTENSION uxmpp UPDATE TO '10.2-2';
SELECT * FROM multi_extension.print_extension_changes();

-- Test downgrade to 10.2-2 from 10.2-3
ALTER EXTENSION uxmpp UPDATE TO '10.2-3';
ALTER EXTENSION uxmpp UPDATE TO '10.2-2';
-- Should be empty result since upgrade+downgrade should be a no-op
SELECT * FROM multi_extension.print_extension_changes();

-- Snapshot of state at 10.2-3
ALTER EXTENSION uxmpp UPDATE TO '10.2-3';
SELECT * FROM multi_extension.print_extension_changes();

-- Test downgrade to 10.2-3 from 10.2-4
ALTER EXTENSION uxmpp UPDATE TO '10.2-4';
ALTER EXTENSION uxmpp UPDATE TO '10.2-3';

-- Make sure that we don't delete ux_depend entries added in
-- columnar--10.2-3--10.2-4.sql when downgrading to 10.2-3.
SELECT COUNT(*)=10
FROM ux_depend
WHERE classid = 'UX_AM'::regclass::oid AND
      objid = (select oid from ux_am where amname = 'COLUMNAR') AND
      objsubid = 0 AND
      refclassid = 'UX_CLASS'::regclass::oid AND
      refobjsubid = 0 AND
      deptype = 'n';

-- Should be empty result since upgrade+downgrade should be a no-op
SELECT * FROM multi_extension.print_extension_changes();

-- Snapshot of state at 10.2-4
ALTER EXTENSION uxmpp UPDATE TO '10.2-4';
SELECT * FROM multi_extension.print_extension_changes();

-- There was a bug when downgrading to 10.2-2 from 10.2-4
-- Test that we do not have any issues with this particular downgrade
ALTER EXTENSION uxmpp UPDATE TO '10.2-2';
ALTER EXTENSION uxmpp UPDATE TO '10.2-4';
SELECT * FROM multi_extension.print_extension_changes();

-- Test downgrade to 10.2-4 from 10.2-5
ALTER EXTENSION uxmpp UPDATE TO '10.2-5';
ALTER EXTENSION uxmpp UPDATE TO '10.2-4';
-- Should be empty result since upgrade+downgrade should be a no-op
SELECT * FROM multi_extension.print_extension_changes();

-- Snapshot of state at 10.2-5
ALTER EXTENSION uxmpp UPDATE TO '10.2-5';
SELECT * FROM multi_extension.print_extension_changes();

-- Make sure that we defined dependencies from all rel objects (tables,
-- indexes, sequences ..) to columnar table access method ...
SELECT ux_class.oid INTO columnar_schema_members
FROM ux_class, ux_namespace
WHERE ux_namespace.oid=ux_class.relnamespace AND
      ux_class.RELNAME NOT LIKE '%_ROWID_%' AND
      ux_namespace.nspname='COLUMNAR';
SELECT refobjid INTO columnar_schema_members_ux_depend
FROM ux_depend
WHERE classid = 'UX_AM'::regclass::oid AND
      objid = (select oid from ux_am where amname = 'COLUMNAR') AND
      objsubid = 0 AND
      refclassid = 'UX_CLASS'::regclass::oid AND
      refobjsubid = 0 AND
      deptype = 'n';

-- ... , so this should be empty,
(TABLE columnar_schema_members EXCEPT TABLE columnar_schema_members_ux_depend)
UNION
(TABLE columnar_schema_members_ux_depend EXCEPT TABLE columnar_schema_members);

-- ... , and both columnar_schema_members_ux_depend & columnar_schema_members
-- should have 10 entries.
SELECT COUNT(*)=10 FROM columnar_schema_members_ux_depend;

DROP TABLE columnar_schema_members, columnar_schema_members_ux_depend;

-- Use a synthetic ux_dist_shard record to show that upgrade fails
-- when there are cstore_fdw tables
INSERT INTO ux_dist_shard (logicalrelid, shardid, shardstorage) VALUES ('ux_dist_shard', 1, 'c');
ALTER EXTENSION uxmpp UPDATE TO '11.0-1';
DELETE FROM ux_dist_shard WHERE shardid = 1;

-- partitioned table count is tracked on UXmpp 11 upgrade
CREATE TABLE e_transactions(order_id varchar(255) NULL, transaction_id int) PARTITION BY LIST(transaction_id);
CREATE TABLE orders_2020_07_01
PARTITION OF e_transactions FOR VALUES IN (1,2,3);
INSERT INTO ux_dist_partition VALUES ('e_transactions'::regclass,'h', '{VAR :varno 1 :varattno 1 :vartype 1043 :vartypmod 259 :varcollid 100 :varlevelsup 0 :varnosyn 1 :varattnosyn 1 :location -1}', 7, 's');

SELECT
	(metadata->>'PARTITIONED_UXMPP_TABLE_EXISTS_PRE_11')::boolean as partitioned_uxmpp_table_exists_pre_11,
	(metadata->>'PARTITIONED_UXMPP_TABLE_EXISTS_PRE_11') IS NULL as is_null
FROM
	ux_dist_node_metadata;

-- Test downgrade to 10.2-5 from 11.0-1
ALTER EXTENSION uxmpp UPDATE TO '11.0-1';

SELECT
	(metadata->>'PARTITIONED_UXMPP_TABLE_EXISTS_PRE_11')::boolean as partitioned_uxmpp_table_exists_pre_11,
	(metadata->>'PARTITIONED_UXMPP_TABLE_EXISTS_PRE_11') IS NULL as is_null
FROM
	ux_dist_node_metadata;

DELETE FROM ux_dist_partition WHERE logicalrelid = 'e_transactions'::regclass;
DROP TABLE e_transactions;

ALTER EXTENSION uxmpp UPDATE TO '10.2-5';
-- Should be empty result since upgrade+downgrade should be a no-op
SELECT * FROM multi_extension.print_extension_changes();

-- Snapshot of state at 11.0-1
ALTER EXTENSION uxmpp UPDATE TO '11.0-1';
SELECT * FROM multi_extension.print_extension_changes();

-- Test downgrade to 11.0-1 from 11.0-2
ALTER EXTENSION uxmpp UPDATE TO '11.0-2';
ALTER EXTENSION uxmpp UPDATE TO '11.0-1';
-- Should be empty result since upgrade+downgrade should be a no-op
SELECT * FROM multi_extension.print_extension_changes();

-- Snapshot of state at 11.0-2
ALTER EXTENSION uxmpp UPDATE TO '11.0-2';
SELECT * FROM multi_extension.print_extension_changes();

-- Test downgrade to 11.0-2 from 11.0-3
ALTER EXTENSION uxmpp UPDATE TO '11.0-3';
ALTER EXTENSION uxmpp UPDATE TO '11.0-2';
-- Should be empty result since upgrade+downgrade should be a no-op
SELECT * FROM multi_extension.print_extension_changes();

-- Snapshot of state at 11.0-3
ALTER EXTENSION uxmpp UPDATE TO '11.0-3';
SELECT * FROM multi_extension.print_extension_changes();

-- Test downgrade to 11.0-3 from 11.0-4
ALTER EXTENSION uxmpp UPDATE TO '11.0-4';
ALTER EXTENSION uxmpp UPDATE TO '11.0-3';
-- Should be empty result since upgrade+downgrade should be a no-op
SELECT * FROM multi_extension.print_extension_changes();

-- Snapshot of state at 11.0-4
ALTER EXTENSION uxmpp UPDATE TO '11.0-4';
SELECT * FROM multi_extension.print_extension_changes();

-- Test downgrade to 11.0-4 from 11.1-1
ALTER EXTENSION uxmpp UPDATE TO '11.1-1';
ALTER EXTENSION uxmpp UPDATE TO '11.0-4';
-- Should be empty result since upgrade+downgrade should be a no-op
SELECT * FROM multi_extension.print_extension_changes();

-- Test CREATE EXTENSION when UXmpp already exists but UXmpp_Columnar does not. Should skip
CREATE EXTENSION IF NOT EXISTS uxmpp;
CREATE EXTENSION uxmpp;
-- Snapshot of state at 11.1-1
ALTER EXTENSION uxmpp UPDATE TO '11.1-1';
SELECT * FROM multi_extension.print_extension_changes();

-- Test downgrade to 11.1-1 from 11.2-1
ALTER EXTENSION uxmpp UPDATE TO '11.2-1';

-- create a table with orphaned shards to see if orphaned shards will be dropped
-- and cleanup records will be created for them
SET uxmpp.shard_replication_factor to 1;
CREATE TABLE table_with_orphaned_shards (a int);
SELECT create_distributed_table('TABLE_WITH_ORPHANED_SHARDS', 'A');
-- show there are 4 placements
SELECT * FROM ux_dist_placement ORDER BY shardid;
-- mark two of them as orphaned
UPDATE ux_dist_placement SET shardstate = 4 WHERE shardid % 2 = 1;

ALTER EXTENSION uxmpp UPDATE TO '11.1-1';

-- show placements and cleanup records
SELECT * FROM ux_dist_placement ORDER BY shardid;
SELECT * FROM ux_dist_cleanup;

-- Should be empty result since upgrade+downgrade should be a no-op
SELECT * FROM multi_extension.print_extension_changes();

-- Snapshot of state at 11.2-1
ALTER EXTENSION uxmpp UPDATE TO '11.2-1';

-- verify that the placements are deleted and cleanup records are created
SELECT * FROM ux_dist_placement ORDER BY shardid;
SELECT * FROM ux_dist_cleanup;

-- error out as cleanup records remain
ALTER EXTENSION uxmpp UPDATE TO '11.0-4';

-- cleanup
SET client_min_messages TO ERROR;
CALL uxmpp_cleanup_orphaned_resources();
DROP TABLE table_with_orphaned_shards;
RESET client_min_messages;

SELECT * FROM multi_extension.print_extension_changes();

DROP TABLE multi_extension.prev_objects, multi_extension.extension_diff;

-- show running version
SHOW uxmpp.version;

-- ensure no unexpected objects were created outside ux_catalog
SELECT uxio.type, uxio.identity
FROM ux_depend AS uxd,
	 ux_extension AS uxe,
	 LATERAL ux_identify_object(uxd.classid, uxd.objid, uxd.objsubid) AS uxio
WHERE uxd.refclassid = 'UX_EXTENSION'::regclass AND
	  uxd.refobjid   = uxe.oid AND
	  uxe.extname    = 'UXMPP' AND
	  uxio.schema    NOT IN ('UX_CATALOG', 'UXMPP', 'UXMPP_INTERNAL', 'TEST', 'COLUMNAR', 'COLUMNAR_INTERNAL', 'UX_TOAST')
ORDER BY 1, 2;

-- see incompatible version errors out
RESET uxmpp.enable_version_checks;
RESET columnar.enable_version_checks;
DROP EXTENSION uxmpp;
DROP EXTENSION uxmpp_columnar;
CREATE EXTENSION uxmpp VERSION '8.0-1';

-- Test non-distributed queries work even in version mismatch
SET uxmpp.enable_version_checks TO 'false';
SET columnar.enable_version_checks TO 'false';
CREATE EXTENSION uxmpp VERSION '8.1-1';
SET uxmpp.enable_version_checks TO 'true';
SET columnar.enable_version_checks TO 'true';

-- Test CREATE TABLE
CREATE TABLE version_mismatch_table(column1 int);

-- Test COPY
\copy version_mismatch_table FROM STDIN;
0
1
2
3
4
\.

-- Test INSERT
INSERT INTO version_mismatch_table(column1) VALUES(5);

-- Test SELECT
SELECT * FROM version_mismatch_table ORDER BY column1;

-- Test SELECT from ux_catalog
SELECT d.datname as "Name",
       ux_catalog.ux_get_userbyid(d.datdba) as "Owner",
       ux_catalog.array_to_string(d.datacl, E'\n') AS "Access privileges"
FROM ux_catalog.ux_database d
ORDER BY 1;

\c
-- We should not distribute table in version mistmatch
SELECT create_distributed_table('VERSION_MISMATCH_TABLE', 'COLUMN1');

-- This function will cause fail in next ALTER EXTENSION
CREATE OR REPLACE FUNCTION ux_catalog.relation_is_a_known_shard(regclass)
RETURNS void LANGUAGE pluxsql
AS $function$
BEGIN
END;
$function$;

SET uxmpp.enable_version_checks TO 'false';
SET columnar.enable_version_checks TO 'false';
-- This will fail because of previous function declaration
ALTER EXTENSION uxmpp UPDATE TO '9.1-1';

-- We can DROP problematic function and continue ALTER EXTENSION even when version checks are on
SET uxmpp.enable_version_checks TO 'true';
SET columnar.enable_version_checks TO 'true';
DROP FUNCTION ux_catalog.relation_is_a_known_shard(regclass);

SET uxmpp.enable_version_checks TO 'false';
SET columnar.enable_version_checks TO 'false';
ALTER EXTENSION uxmpp UPDATE TO '9.1-1';

-- Test updating to the latest version without specifying the version number
ALTER EXTENSION uxmpp UPDATE;

-- re-create in newest version
DROP EXTENSION uxmpp;
DROP EXTENSION uxmpp_columnar;
\c
CREATE EXTENSION uxmpp;

-- test cache invalidation in workers
\c - - - :WORKER_1_PORT

DROP EXTENSION uxmpp;
DROP EXTENSION uxmpp_columnar;
SET uxmpp.enable_version_checks TO 'false';
SET columnar.enable_version_checks TO 'false';
CREATE EXTENSION uxmpp VERSION '8.0-1';
SET uxmpp.enable_version_checks TO 'true';
SET columnar.enable_version_checks TO 'true';
-- during ALTER EXTENSION, we should invalidate the cache
ALTER EXTENSION uxmpp UPDATE;

-- if cache is invalidated succesfull, this \d should work without any problem
\d

\c - - - :MASTER_PORT

-- test https://github.com/uxmppdata/uxmpp/issues/3409
CREATE USER testuser2 SUPERUSER;
SET ROLE testuser2;
DROP EXTENSION UXmpp;
-- Loop until we see there's no maintenance daemon running
--DO LANGUAGE PLUXSQL $$begin
--    for i in 0 .. 100 loop
--        if i = 100 then raise 'Waited too long'; end if;
--        PERFORM ux_stat_clear_snapshot();
--        perform * from ux_stat_activity where application_name = 'UXmpp Maintenance Daemon';
--        if not found then exit; end if;
--        perform ux_sleep(0.1);
--    end loop;
--end$$;
--SELECT datname, usename FROM ux_stat_activity WHERE application_name = 'UXmpp Maintenance Daemon';
CREATE EXTENSION UXmpp;
-- Loop until we there's a maintenance daemon running
DO LANGUAGE PLUXSQL $$begin
    for i in 0 .. 100 loop
        if i = 100 then raise 'Waited too long'; end if;
        PERFORM ux_stat_clear_snapshot();
        perform * from ux_stat_activity where application_name = 'UXmpp Maintenance Daemon';
        if found then exit; end if;
        perform ux_sleep(0.1);
    end loop;
end$$;
--SELECT datname, usename FROM ux_stat_activity WHERE application_name = 'UXmpp Maintenance Daemon';
RESET ROLE;

-- check that maintenance daemon gets (re-)started for the right user
DROP EXTENSION uxmpp;
CREATE USER testuser SUPERUSER;
SET ROLE testuser;
CREATE EXTENSION uxmpp;

SELECT datname, current_database(),
    usename, (SELECT extowner::regrole::text FROM ux_extension WHERE extname = 'UXMPP')
FROM test.maintenance_worker();

-- and recreate as the right owner
RESET ROLE;
DROP EXTENSION uxmpp;
CREATE EXTENSION uxmpp;


-- Check that maintenance daemon can also be started in another database
CREATE DATABASE another;
\c ANOTHER
CREATE EXTENSION uxmpp;

CREATE SCHEMA test;
:CREATE_FUNCTION_TEST_MAINTENANCE_WORKER

-- see that the daemon started
SELECT datname, current_database(),
    usename, (SELECT extowner::regrole::text FROM ux_extension WHERE extname = 'UXMPP')
FROM test.maintenance_worker();

-- Test that database with active worker can be dropped.
\c REGRESSION

CREATE SCHEMA test_daemon;

-- we create a similar function on the regression database
-- note that this function checks for the existence of the daemon
-- when not found, returns true else tries for 5 times and
-- returns false
CREATE OR REPLACE FUNCTION test_daemon.maintenance_daemon_died(p_dbname text)
    RETURNS boolean
    LANGUAGE pluxsql
AS $$
DECLARE
   activity record;
BEGIN
    PERFORM ux_stat_clear_snapshot();
    SELECT * INTO activity FROM ux_stat_activity
    WHERE application_name = 'UXmpp Maintenance Daemon' AND datname = p_dbname;
    IF activity.pid IS NULL THEN
        RETURN true;
    ELSE
        RETURN false;
    END IF;
END;
$$;

-- drop the database and see that the daemon is dead
DROP DATABASE another;
SELECT
    *
FROM
    test_daemon.maintenance_daemon_died('another');

-- we don't need the schema and the function anymore
DROP SCHEMA test_daemon CASCADE;


-- verify uxmpp does not crash while creating a table when run against an older worker
-- create_distributed_table piggybacks multiple commands into single one, if one worker
-- did not have the required UDF it should fail instead of crash.

-- create a test database, configure uxmpp with single node
CREATE DATABASE another;
\c - - - :WORKER_1_PORT
CREATE DATABASE another;
\c - - - :MASTER_PORT

\c ANOTHER
CREATE EXTENSION uxmpp;
\c - - - :WORKER_1_PORT
CREATE EXTENSION uxmpp;
\c - - - :MASTER_PORT

SELECT FROM master_add_node('localhost', :WORKER_1_PORT);

\c - - - :WORKER_1_PORT
ALTER FUNCTION assign_distributed_transaction_id(initiator_node_identifier integer, transaction_number bigint, transaction_stamp timestamp with time zone)
RENAME TO dummy_assign_function;

\c - - - :MASTER_PORT
SET uxmpp.shard_replication_factor to 1;
-- create_distributed_table command should fail
CREATE TABLE t1(a int, b int);
SET client_min_messages TO ERROR;
DO LANGUAGE PLUXSQL $$
BEGIN
        BEGIN
                SELECT create_distributed_table('T1', 'A');
        EXCEPTION WHEN OTHERS THEN
                RAISE 'create distributed table failed';
        END;
END;
$$;

\c REGRESSION
\c - - - :MASTER_PORT
DROP DATABASE another;

\c - - - :WORKER_1_PORT
DROP DATABASE another;

\c - - - :MASTER_PORT
-- only the regression database should have a maintenance daemon
SELECT count(*) FROM ux_stat_activity WHERE application_name = 'UXmpp Maintenance Daemon';

-- recreate the extension immediately after the maintenancae daemon errors
SELECT ux_cancel_backend(pid) FROM ux_stat_activity WHERE application_name = 'UXmpp Maintenance Daemon';
DROP EXTENSION uxmpp;
CREATE EXTENSION uxmpp;

-- wait for maintenance daemon restart
SELECT datname, current_database(),
    usename, (SELECT extowner::regrole::text FROM ux_extension WHERE extname = 'UXMPP')
FROM test.maintenance_worker();

-- confirm that there is only one maintenance daemon
SELECT count(*) FROM ux_stat_activity WHERE application_name = 'UXmpp Maintenance Daemon';

-- kill the maintenance daemon
SELECT ux_cancel_backend(pid) FROM ux_stat_activity WHERE application_name = 'UXmpp Maintenance Daemon';

-- reconnect
\c - - - :MASTER_PORT
-- run something that goes through planner hook and therefore kicks of maintenance daemon
SELECT 1;

-- wait for maintenance daemon restart
SELECT datname, current_database(),
    usename, (SELECT extowner::regrole::text FROM ux_extension WHERE extname = 'UXMPP')
FROM test.maintenance_worker();

-- confirm that there is only one maintenance daemon
SELECT count(*) FROM ux_stat_activity WHERE application_name = 'UXmpp Maintenance Daemon';

-- confirm that we can create a distributed table concurrently on an empty node
DROP EXTENSION uxmpp;
CREATE EXTENSION uxmpp;
CREATE TABLE test (x int, y int);
INSERT INTO test VALUES (1,2);
SET uxmpp.shard_replication_factor TO 1;
SELECT create_distributed_table_concurrently('TEST','X');
DROP TABLE test;
TRUNCATE ux_dist_node;

-- confirm that we can create a distributed table on an empty node
CREATE TABLE test (x int, y int);
INSERT INTO test VALUES (1,2);
SET uxmpp.shard_replication_factor TO 1;
SELECT create_distributed_table('TEST','X');
DROP TABLE test;
TRUNCATE ux_dist_node;

-- confirm that we can create a reference table on an empty node
CREATE TABLE test (x int, y int);
INSERT INTO test VALUES (1,2);
SELECT create_reference_table('test');
DROP TABLE test;
TRUNCATE ux_dist_node;

-- confirm that we can create a local table on an empty node
CREATE TABLE test (x int, y int);
INSERT INTO test VALUES (1,2);
SELECT uxmpp_add_local_table_to_metadata('test');
DROP TABLE test;
DROP EXTENSION uxmpp;
CREATE EXTENSION uxmpp;

DROP TABLE version_mismatch_table;
DROP SCHEMA multi_extension;
