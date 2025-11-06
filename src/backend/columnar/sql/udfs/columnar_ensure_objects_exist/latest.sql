-- uxmpp_internal.columnar_ensure_objects_exist is an internal helper function to create
-- missing objects, anything related to the table access methods.
-- Since the API for table access methods is only available in UX12 we can't create these
-- objects when UXmpp is installed in UX11. Once uxmpp is installed on UX11 the user can
-- upgrade their database to UX12. Now they require the table access method objects that
-- we couldn't create before.
-- This internal function is called from `uxmpp_finish_ux_upgrade` which the user is
-- required to call after a UX major upgrade.
CREATE OR REPLACE FUNCTION uxmpp_internal.columnar_ensure_objects_exist()
    RETURNS void
    LANGUAGE pluxsql
    SET search_path = ux_catalog
AS $ceoe$
BEGIN

-- when uxdb is version 12 or above we need to create the tableam. If the tableam
-- exist we assume all objects have been created.
IF substring(current_Setting('server_version'), '\d+')::int >= 12 THEN
IF NOT EXISTS (SELECT 1 FROM ux_am WHERE amname = 'columnar') THEN

#include "../columnar_handler/10.0-1.sql"

#include "../alter_columnar_table_set/10.0-1.sql"

#include "../alter_columnar_table_reset/10.0-1.sql"

    -- add the missing objects to the extension
    ALTER EXTENSION uxmpp ADD FUNCTION columnar.columnar_handler(internal);
    ALTER EXTENSION uxmpp ADD ACCESS METHOD columnar;
    ALTER EXTENSION uxmpp ADD FUNCTION ux_catalog.alter_columnar_table_set(
        table_name regclass,
        chunk_group_row_limit int,
        stripe_row_limit int,
        compression name,
        compression_level int);
    ALTER EXTENSION uxmpp ADD FUNCTION ux_catalog.alter_columnar_table_reset(
        table_name regclass,
        chunk_group_row_limit bool,
        stripe_row_limit bool,
        compression bool,
        compression_level bool);

END IF;
END IF;
END;
$ceoe$;

COMMENT ON FUNCTION uxmpp_internal.columnar_ensure_objects_exist()
    IS 'internal function to be called by ux_catalog.uxmpp_finish_ux_upgrade responsible for creating the columnar objects';
