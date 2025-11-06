-- uxmpp--10.0-1--10.0-2

--#include "../../columnar/sql/columnar--10.0-1--10.0-2.sql"
DO LANGUAGE PLUXSQL $check_columnar$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM ux_catalog.ux_extension AS e
             INNER JOIN ux_catalog.ux_depend AS d ON (d.refobjid = e.oid)
             INNER JOIN ux_catalog.ux_proc AS p ON (p.oid = d.objid)
             WHERE e.extname='uxmpp_columnar' and p.proname = 'columnar_handler'
  ) THEN
    #include "../../columnar/sql/columnar--10.0-1--10.0-2.sql"
  END IF;
END;
$check_columnar$;

GRANT SELECT ON public.uxmpp_tables TO public;

