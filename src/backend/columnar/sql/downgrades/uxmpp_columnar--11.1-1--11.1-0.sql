CREATE OR REPLACE FUNCTION ux_catalog.alter_columnar_table_set(
    table_name regclass,
    chunk_group_row_limit int DEFAULT NULL,
    stripe_row_limit int DEFAULT NULL,
    compression name DEFAULT null,
    compression_level int DEFAULT NULL)
    RETURNS void
    LANGUAGE C
AS 'MODULE_PATHNAME', 'alter_columnar_table_set';

COMMENT ON FUNCTION ux_catalog.alter_columnar_table_set(
    table_name regclass,
    chunk_group_row_limit int,
    stripe_row_limit int,
    compression name,
    compression_level int)
IS 'set one or more options on a columnar table, when set to NULL no change is made';
CREATE OR REPLACE FUNCTION ux_catalog.alter_columnar_table_reset(
    table_name regclass,
    chunk_group_row_limit bool DEFAULT false,
    stripe_row_limit bool DEFAULT false,
    compression bool DEFAULT false,
    compression_level bool DEFAULT false)
    RETURNS void
    LANGUAGE C
AS 'MODULE_PATHNAME', 'alter_columnar_table_reset';

COMMENT ON FUNCTION ux_catalog.alter_columnar_table_reset(
    table_name regclass,
    chunk_group_row_limit bool,
    stripe_row_limit bool,
    compression bool,
    compression_level bool)
IS 'reset on or more options on a columnar table to the system defaults';

CREATE OR REPLACE FUNCTION columnar_internal.columnar_ensure_am_depends_catalog()
  RETURNS void
  LANGUAGE pluxsql
  SET search_path = ux_catalog
AS $func$
BEGIN
  INSERT INTO ux_depend
  SELECT -- Define a dependency edge from "columnar table access method" ..
         'ux_am'::regclass::oid as classid,
         (select oid from ux_am where amname = 'columnar') as objid,
         0 as objsubid,
         -- ... to each object that is registered to ux_class and that lives
         -- in "columnar" schema. That contains catalog tables, indexes
         -- created on them and the sequences created in "columnar" schema.
         --
         -- Given the possibility of user might have created their own objects
         -- in columnar schema, we explicitly specify list of objects that we
         -- are interested in.
         'ux_class'::regclass::oid as refclassid,
         columnar_schema_members.relname::regclass::oid as refobjid,
         0 as refobjsubid,
         'n' as deptype
  FROM (VALUES ('columnar.chunk'),
               ('columnar.chunk_group'),
               ('columnar.chunk_group_pkey'),
               ('columnar.chunk_pkey'),
               ('columnar.options'),
               ('columnar.options_pkey'),
               ('columnar.storageid_seq'),
               ('columnar.stripe'),
               ('columnar.stripe_first_row_number_idx'),
               ('columnar.stripe_pkey')
       ) columnar_schema_members(relname)
  -- Avoid inserting duplicate entries into ux_depend.
  EXCEPT TABLE ux_depend;
END;
$func$;
COMMENT ON FUNCTION columnar_internal.columnar_ensure_am_depends_catalog()
  IS 'internal function responsible for creating dependencies from columnar '
     'table access method to the rel objects in columnar schema';

DROP VIEW columnar.options;
DROP VIEW columnar.stripe;
DROP VIEW columnar.chunk_group;
DROP VIEW columnar.chunk;
DROP VIEW columnar.storage;
DROP FUNCTION columnar.get_storage_id(regclass);

DROP SCHEMA columnar;

-- move columnar_internal functions back to uxmpp_internal

ALTER FUNCTION columnar_internal.upgrade_columnar_storage(regclass) SET SCHEMA uxmpp_internal;
ALTER FUNCTION columnar_internal.downgrade_columnar_storage(regclass) SET SCHEMA uxmpp_internal;
ALTER FUNCTION columnar_internal.columnar_ensure_am_depends_catalog() SET SCHEMA uxmpp_internal;

ALTER SCHEMA columnar_internal RENAME TO columnar;
GRANT USAGE ON SCHEMA columnar TO PUBLIC;
GRANT SELECT ON columnar.options TO PUBLIC;
GRANT SELECT ON columnar.stripe TO PUBLIC;
GRANT SELECT ON columnar.chunk_group TO PUBLIC;

-- detach relations from uxmpp_columnar

ALTER EXTENSION uxmpp_columnar DROP SCHEMA columnar;
ALTER EXTENSION uxmpp_columnar DROP SEQUENCE columnar.storageid_seq;
-- columnar tables
ALTER EXTENSION uxmpp_columnar DROP TABLE columnar.options;
ALTER EXTENSION uxmpp_columnar DROP TABLE columnar.stripe;
ALTER EXTENSION uxmpp_columnar DROP TABLE columnar.chunk_group;
ALTER EXTENSION uxmpp_columnar DROP TABLE columnar.chunk;

ALTER EXTENSION uxmpp_columnar DROP FUNCTION columnar.columnar_handler;
ALTER EXTENSION uxmpp_columnar DROP ACCESS METHOD columnar;
ALTER EXTENSION uxmpp_columnar DROP FUNCTION ux_catalog.alter_columnar_table_set;
ALTER EXTENSION uxmpp_columnar DROP FUNCTION ux_catalog.alter_columnar_table_reset;

-- functions under uxmpp_internal for columnar
ALTER EXTENSION uxmpp_columnar DROP FUNCTION uxmpp_internal.upgrade_columnar_storage;
ALTER EXTENSION uxmpp_columnar DROP FUNCTION uxmpp_internal.downgrade_columnar_storage;
ALTER EXTENSION uxmpp_columnar DROP FUNCTION uxmpp_internal.columnar_ensure_am_depends_catalog;
