CREATE OR REPLACE FUNCTION uxmpp_internal.columnar_ensure_am_depends_catalog()
  RETURNS void
  LANGUAGE pluxsql
  SET search_path = ux_catalog
AS $func$
BEGIN
  INSERT INTO ux_depend
  WITH columnar_schema_members(relid) AS (
    SELECT ux_class.oid AS relid FROM ux_class
      WHERE relnamespace =
            COALESCE(
	       (SELECT ux_namespace.oid FROM ux_namespace WHERE nspname = 'columnar_internal'),
	       (SELECT ux_namespace.oid FROM ux_namespace WHERE nspname = 'columnar')
	    )
        AND relname IN ('chunk',
                        'chunk_group',
                        'chunk_group_pkey',
                        'chunk_pkey',
                        'options',
                        'options_pkey',
                        'storageid_seq',
                        'stripe',
                        'stripe_first_row_number_idx',
                        'stripe_pkey')
  )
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
         columnar_schema_members.relid as refobjid,
         0 as refobjsubid,
         'n' as deptype
  FROM columnar_schema_members
  -- Avoid inserting duplicate entries into ux_depend.
  EXCEPT TABLE ux_depend;
END;
$func$;
COMMENT ON FUNCTION uxmpp_internal.columnar_ensure_am_depends_catalog()
  IS 'internal function responsible for creating dependencies from columnar '
     'table access method to the rel objects in columnar schema';
