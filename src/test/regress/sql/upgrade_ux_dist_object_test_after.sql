-- run this test only when old uxmpp version is earlier than 10.0
\set upgrade_test_old_uxmpp_version `echo "$UXMPP_OLD_VERSION"`
SELECT substring(:'upgrade_test_old_uxmpp_version', 'v(\d+)\.\d+\.\d+')::int < 10
AS upgrade_test_old_uxmpp_version_lt_10_0;
\gset
\if :upgrade_test_old_uxmpp_version_lt_10_0
\else
\q
\endif

-- drop objects from previous test (uprade_basic_after.sql) for a clean test
-- drop upgrade_basic schema and switch back to public schema
SET search_path to public;
DROP SCHEMA upgrade_basic CASCADE;

-- as we updated uxmpp to available version,
--   "isn" extension
--   "new_schema" schema
--   "public" schema
--   "fooschema" schema
--   "footype" type (under schema 'fooschema')
-- will now be marked as distributed
-- but,
--   "seg" extension
-- will not be marked as distributed

-- see underlying objects
SELECT i.* FROM ux_catalog.ux_dist_object, ux_identify_object_as_address(classid, objid, objsubid) i ORDER BY 1, 2, 3;
