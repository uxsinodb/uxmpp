CREATE TABLE ref_not_autoconverted(a int unique);
CREATE TABLE uxmpp_local_autoconverted(a int unique references ref_not_autoconverted(a));
CREATE TABLE uxmpp_local_not_autoconverted(a int unique);
select create_reference_table('ref_not_autoconverted');
select uxmpp_add_local_table_to_metadata('uxmpp_local_not_autoconverted');
select logicalrelid, autoconverted from ux_dist_partition
    where logicalrelid IN ('uxmpp_local_autoconverted'::regclass,
                           'uxmpp_local_not_autoconverted'::regclass);

CREATE EXTENSION uxdb_fdw;
CREATE SERVER foreign_server
        FOREIGN DATA WRAPPER uxdb_fdw
        OPTIONS (host 'localhost', dbname 'regression');
CREATE USER MAPPING FOR CURRENT_USER
        SERVER foreign_server
        OPTIONS (user 'uxdb');
CREATE FOREIGN TABLE foreign_table (
        id integer NOT NULL,
        data text,
        a bigserial
)
        SERVER foreign_server
        OPTIONS (schema_name 'foreign_tables_schema_mx', table_name 'foreign_table_test');

select uxmpp_add_local_table_to_metadata('foreign_table');
