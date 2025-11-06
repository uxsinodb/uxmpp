CREATE SCHEMA propagate_foreign_server;
SET search_path TO propagate_foreign_server;

-- remove node to add later
SELECT uxmpp_remove_node('localhost', :worker_1_port);

-- not related, but added here to test propagation of aggregates
-- to newly added nodes
CREATE AGGREGATE array_agg (anynonarray)
(
    sfunc = array_agg_transfn,
    stype = internal,
    finalfunc = array_agg_finalfn,
    finalfunc_extra
);

-- create schema, extension and foreign server while the worker is removed
SET uxmpp.enable_ddl_propagation TO OFF;
CREATE SCHEMA test_dependent_schema;
CREATE EXTENSION uxdb_fdw WITH SCHEMA test_dependent_schema;
SET uxmpp.enable_ddl_propagation TO ON;
CREATE SERVER foreign_server_dependent_schema
        FOREIGN DATA WRAPPER uxdb_fdw
        OPTIONS (host 'test');
CREATE FOREIGN TABLE foreign_table (
        id integer NOT NULL,
        data text
)
        SERVER foreign_server_dependent_schema
        OPTIONS (schema_name 'test_dependent_schema', table_name 'foreign_table_test');

SELECT 1 FROM uxmpp_add_node('localhost', :master_port, groupId=>0);

-- verify that the aggregate is propagated to the new node
SELECT run_command_on_workers($$select aggfnoid from ux_aggregate where aggfnoid::text like '%propagate_foreign_server.array_agg%';$$);

-- verify that the aggregate is added top ux_dist_object on the new node
SELECT run_command_on_workers($$SELECT count(*) from ux_catalog.ux_dist_object where objid = 'propagate_foreign_server.array_agg'::regproc;$$);

SELECT uxmpp_add_local_table_to_metadata('foreign_table');
ALTER TABLE foreign_table OWNER TO ux_monitor;

SELECT 1 FROM uxmpp_add_node('localhost', :worker_1_port);

-- verify the dependent schema and the foreign server are created on the newly added worker
SELECT run_command_on_workers(
        $$SELECT COUNT(*) FROM ux_namespace WHERE nspname = 'test_dependent_schema';$$);
SELECT run_command_on_workers(
        $$SELECT COUNT(*)=1 FROM ux_foreign_server WHERE srvname = 'foreign_server_dependent_schema';$$);

-- verify the owner is altered on workers
SELECT run_command_on_workers($$select r.rolname from ux_roles r join ux_class c on r.oid=c.relowner where relname = 'foreign_table';$$);

CREATE SERVER foreign_server_to_drop
        FOREIGN DATA WRAPPER uxdb_fdw
        OPTIONS (host 'test');

DROP FOREIGN TABLE foreign_table;
DROP SERVER foreign_server_dependent_schema, foreign_server_to_drop;
SELECT uxmpp_remove_node('localhost', :master_port);

SET client_min_messages TO ERROR;
DROP SCHEMA test_dependent_schema CASCADE;
RESET client_min_messages;

-- test propagating foreign server creation
CREATE EXTENSION uxdb_fdw;
CREATE SERVER foreign_server TYPE 'test_type' VERSION 'v1'
        FOREIGN DATA WRAPPER uxdb_fdw
        OPTIONS (host 'testhost', port '52025', dbname 'testdb');

SELECT COUNT(*)=1 FROM ux_foreign_server WHERE srvname = 'foreign_server';

-- verify that the server is created on the worker
SELECT run_command_on_workers(
        $$SELECT COUNT(*)=1 FROM ux_foreign_server WHERE srvname = 'foreign_server';$$);

ALTER SERVER foreign_server OPTIONS (ADD "fdw_startup_cost" '1000');
ALTER SERVER foreign_server OPTIONS (ADD passfile 'to_be_dropped');
ALTER SERVER foreign_server OPTIONS (SET host 'localhost');
ALTER SERVER foreign_server OPTIONS (DROP port, DROP dbname);
ALTER SERVER foreign_server OPTIONS (ADD port :'master_port', dbname 'regression', DROP passfile);
ALTER SERVER foreign_server RENAME TO "foreign'server_1!";

-- test alter owner
SELECT rolname FROM ux_roles JOIN ux_foreign_server ON (ux_roles.oid=ux_foreign_server.srvowner) WHERE srvname = 'foreign''server_1!';
ALTER SERVER "foreign'server_1!" OWNER TO ux_monitor;

-- verify that the server is renamed on the worker
SELECT run_command_on_workers(
        $$SELECT srvoptions FROM ux_foreign_server WHERE srvname = 'foreign''server_1!';$$);

-- verify the owner is changed
SELECT run_command_on_workers(
        $$SELECT rolname FROM ux_roles WHERE oid IN (SELECT srvowner FROM ux_foreign_server WHERE srvname = 'foreign''server_1!');$$);

-- verify the owner is changed on the coordinator
SELECT rolname FROM ux_roles JOIN ux_foreign_server ON (ux_roles.oid=ux_foreign_server.srvowner) WHERE srvname = 'foreign''server_1!';
DROP SERVER IF EXISTS "foreign'server_1!" CASCADE;

-- verify that the server is dropped on the worker
SELECT run_command_on_workers(
        $$SELECT COUNT(*)=0 FROM ux_foreign_server WHERE srvname = 'foreign''server_1!';$$);

\c - - - :worker_1_port
-- not allowed on the worker
ALTER SERVER foreign_server OPTIONS (ADD async_capable 'False');

CREATE SERVER foreign_server_1 TYPE 'test_type' VERSION 'v1'
         FOREIGN DATA WRAPPER uxdb_fdw
         OPTIONS (host 'testhost', port '52025', dbname 'testdb');

\c - - - :master_port
DROP SCHEMA propagate_foreign_server CASCADE;
