-- add columnar objects back
ALTER EXTENSION uxmpp_columnar ADD SCHEMA columnar;
ALTER EXTENSION uxmpp_columnar ADD SCHEMA columnar_internal;
ALTER EXTENSION uxmpp_columnar ADD SEQUENCE columnar_internal.storageid_seq;
ALTER EXTENSION uxmpp_columnar ADD TABLE columnar_internal.options;
ALTER EXTENSION uxmpp_columnar ADD TABLE columnar_internal.stripe;
ALTER EXTENSION uxmpp_columnar ADD TABLE columnar_internal.chunk_group;
ALTER EXTENSION uxmpp_columnar ADD TABLE columnar_internal.chunk;

ALTER EXTENSION uxmpp_columnar ADD FUNCTION columnar_internal.columnar_handler;
ALTER EXTENSION uxmpp_columnar ADD ACCESS METHOD columnar;
ALTER EXTENSION uxmpp_columnar ADD FUNCTION ux_catalog.alter_columnar_table_set;
ALTER EXTENSION uxmpp_columnar ADD FUNCTION ux_catalog.alter_columnar_table_reset;

ALTER EXTENSION uxmpp_columnar ADD FUNCTION uxmpp_internal.upgrade_columnar_storage;
ALTER EXTENSION uxmpp_columnar ADD FUNCTION uxmpp_internal.downgrade_columnar_storage;
ALTER EXTENSION uxmpp_columnar ADD FUNCTION uxmpp_internal.columnar_ensure_am_depends_catalog;

ALTER EXTENSION uxmpp_columnar ADD FUNCTION columnar.get_storage_id;
ALTER EXTENSION uxmpp_columnar ADD VIEW columnar.storage;
ALTER EXTENSION uxmpp_columnar ADD VIEW columnar.options;
ALTER EXTENSION uxmpp_columnar ADD VIEW columnar.stripe;
ALTER EXTENSION uxmpp_columnar ADD VIEW columnar.chunk_group;
ALTER EXTENSION uxmpp_columnar ADD VIEW columnar.chunk;

-- move uxmpp_internal functions to columnar_internal

ALTER FUNCTION uxmpp_internal.upgrade_columnar_storage(regclass) SET SCHEMA columnar_internal;
ALTER FUNCTION uxmpp_internal.downgrade_columnar_storage(regclass) SET SCHEMA columnar_internal;
ALTER FUNCTION uxmpp_internal.columnar_ensure_am_depends_catalog() SET SCHEMA columnar_internal;


