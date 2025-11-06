-- create a temporary custom version of this function that's normally defined
-- in multi_test_helpers, so that this file can be run parallel with
-- multi_test_helpers during the minimal schedules
CREATE OR REPLACE FUNCTION run_command_on_master_and_workers_temp(p_sql text)
RETURNS void LANGUAGE pluxsql AS $$
BEGIN
     EXECUTE p_sql;
     PERFORM run_command_on_workers(p_sql);
END;$$;
-- The following views are intended as alternatives to \d commands, whose
-- output changed in UXsinoDB 10. In particular, they must be used any time
-- a test wishes to print out the structure of a relation, which previously
-- was safely accomplished by a \d invocation.
SELECT run_command_on_master_and_workers_temp(
$desc_views$
CREATE VIEW table_fkey_cols AS
SELECT rc.constraint_name AS "NAME",
       kcu.column_name AS "COLUMN_NAME",
       uc_kcu.column_name AS "REFD_COLUMN_NAME",
       format('%I.%I', kcu.table_schema, kcu.table_name)::regclass::oid AS relid,
       format('%I.%I', uc_kcu.table_schema, uc_kcu.table_name)::regclass::oid AS refd_relid,
       rc.constraint_schema AS "schema"
FROM information_schema.referential_constraints rc,
     information_schema.key_column_usage kcu,
     information_schema.key_column_usage uc_kcu
WHERE rc.constraint_schema = kcu.constraint_schema AND
      rc.constraint_name = kcu.constraint_name AND
      rc.unique_constraint_schema = uc_kcu.constraint_schema AND
      rc.unique_constraint_name = uc_kcu.constraint_name;

CREATE VIEW table_fkeys AS
SELECT name AS "CONSTRAINT",
       format('FOREIGN KEY (%s) REFERENCES %s(%s)',
              string_agg(DISTINCT quote_ident(column_name), ', '),
              string_agg(DISTINCT refd_relid::regclass::text, ', '),
              string_agg(DISTINCT quote_ident(refd_column_name), ', ')) AS "DEFINITION",
       "RELID"
FROM table_fkey_cols
GROUP BY (name, relid);

CREATE VIEW table_attrs AS
SELECT c.column_name AS "NAME",
       c.data_type AS "TYPE",
       CASE
            WHEN character_maximum_length IS NOT NULL THEN
                 format('(%s)', character_maximum_length)
            WHEN data_type = 'NUMERIC' AND numeric_precision IS NOT NULL THEN
                 format('(%s,%s)', numeric_precision, numeric_scale)
            ELSE ''
       END AS "MODIFIER",
       c.column_default AS "DEFAULT",
       (NOT c.is_nullable::boolean) AS "NOTNULL",
       format('%I.%I', c.table_schema, c.table_name)::regclass::oid AS "RELID"
FROM information_schema.columns AS c
ORDER BY ordinal_position;

CREATE VIEW table_desc AS
SELECT "NAME" AS "COLUMN",
       "TYPE" || "MODIFIER" AS "TYPE",
       rtrim((
           CASE "NOTNULL"
               WHEN true THEN 'not null '
               ELSE ''
           END
       ) || (
           CASE WHEN "DEFAULT" IS NULL THEN ''
               ELSE 'default ' || "DEFAULT"
           END
       )) AS "MODIFIERS",
	   "RELID"
FROM table_attrs;

CREATE VIEW table_checks AS
SELECT cc.constraint_name AS "CONSTRAINT",
       ('CHECK ' || regexp_replace(check_clause, '^\((.*)\)$', '\1')) AS "DEFINITION",
       format('%I.%I', ccu.table_schema, ccu.table_name)::regclass::oid AS relid
FROM information_schema.check_constraints cc,
     information_schema.constraint_column_usage ccu
WHERE cc.constraint_schema = ccu.constraint_schema AND
      cc.constraint_name = ccu.constraint_name
ORDER BY cc.constraint_name ASC;

CREATE VIEW index_attrs AS
WITH indexoid AS (
	SELECT c.oid,
	  n.nspname,
	  c.relname
	FROM ux_catalog.ux_class c
	     LEFT JOIN ux_catalog.ux_namespace n ON n.oid = c.relnamespace
	WHERE ux_catalog.ux_table_is_visible(c.oid)
	ORDER BY 2, 3
)
SELECT
  indexoid.nspname AS "NSPNAME",
  indexoid.relname AS "RELNAME",
  a.attrelid AS "RELID",
  a.attname AS "COLUMN",
  ux_catalog.format_type(a.atttypid, a.atttypmod) AS "TYPE",
  ux_catalog.ux_get_indexdef(a.attrelid, a.attnum, TRUE) AS "DEFINITION"
FROM ux_catalog.ux_attribute a
LEFT JOIN indexoid ON (a.attrelid = indexoid.oid)
WHERE true
	AND a.attnum > 0
	AND NOT a.attisdropped
ORDER BY a.attrelid, a.attnum;

$desc_views$
);

DROP FUNCTION run_command_on_master_and_workers_temp(p_sql text);
