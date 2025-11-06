SELECT rolname, rolsuper, rolinherit, rolcreaterole, rolcreatedb, rolcanlogin, rolreplication, rolbypassrls, rolconnlimit, rolpassword, rolvaliduntil FROM ux_authid WHERE rolname LIKE 'CREATE\_%' ORDER BY rolname;
SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE 'CREATE\_%' ORDER BY 1, 2;

\c - - - :WORKER_1_PORT

SELECT rolname, rolsuper, rolinherit, rolcreaterole, rolcreatedb, rolcanlogin, rolreplication, rolbypassrls, rolconnlimit, rolpassword, rolvaliduntil FROM ux_authid WHERE rolname LIKE 'CREATE\_%' ORDER BY rolname;
SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE 'CREATE\_%' ORDER BY 1, 2;

\c - - - :MASTER_PORT

CREATE ROLE create_role;
CREATE ROLE create_role_2;
CREATE USER create_user;
CREATE USER create_user_2;
CREATE GROUP create_group;
CREATE GROUP create_group_2;

-- show that create role fails if sysid option is given as non-int
CREATE ROLE create_role_sysid SYSID "123";
-- show that create role accepts sysid option as int
CREATE ROLE create_role_sysid SYSID 123;

SELECT master_remove_node('localhost', :WORKER_2_PORT);

CREATE ROLE create_role_with_everything superuser createdb createrole inherit login replication bypassrls connection limit 105 password 'strong_password123^' valid until '2045-05-05 00:00:00.00+00' IN ROLE create_role, create_group ROLE create_user, create_group_2 ADMIN create_role_2, create_user_2;
CREATE ROLE create_role_with_nothing nosuperuser nocreatedb nocreaterole noinherit nologin noreplication nobypassrls connection limit 3 password 'weakpassword' valid until '2015-05-05 00:00:00.00+00';

-- show that creating role from worker node is only allowed when create role
-- propagation is off
\c - - - :WORKER_1_PORT
CREATE ROLE role_on_worker;

BEGIN;
SET uxmpp.enable_create_role_propagation TO off;
CREATE ROLE role_on_worker;
ROLLBACK;

\c - - - :MASTER_PORT

-- edge case role names
CREATE ROLE "CREATE_ROLE'EDGE";
CREATE ROLE "CREATE_ROLE""EDGE";

-- test grant role
GRANT create_group TO create_role;
GRANT create_group TO create_role_2 WITH ADMIN OPTION;

SELECT rolname, rolsuper, rolinherit, rolcreaterole, rolcreatedb, rolcanlogin, rolreplication, rolbypassrls, rolconnlimit, (rolpassword != '') as pass_not_empty, rolvaliduntil FROM ux_authid WHERE rolname LIKE 'CREATE\_%' ORDER BY rolname;
SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE 'CREATE\_%' ORDER BY 1, 2;

\c - - - :WORKER_1_PORT

SELECT rolname, rolsuper, rolinherit, rolcreaterole, rolcreatedb, rolcanlogin, rolreplication, rolbypassrls, rolconnlimit, (rolpassword != '') as pass_not_empty, rolvaliduntil FROM ux_authid WHERE rolname LIKE 'CREATE\_%' ORDER BY rolname;
SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE 'CREATE\_%' ORDER BY 1, 2;

\c - - - :MASTER_PORT

SELECT 1 FROM master_add_node('localhost', :WORKER_2_PORT);

\c - - - :WORKER_2_PORT

SELECT rolname, rolsuper, rolinherit, rolcreaterole, rolcreatedb, rolcanlogin, rolreplication, rolbypassrls, rolconnlimit, (rolpassword != '') as pass_not_empty, rolvaliduntil FROM ux_authid WHERE rolname LIKE 'CREATE\_%' ORDER BY rolname;
SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE 'CREATE\_%' ORDER BY 1, 2;

\c - - - :MASTER_PORT

DROP ROLE create_role_with_everything;
REVOKE create_group FROM create_role;
REVOKE ADMIN OPTION FOR create_group FROM create_role_2;

\c - - - :MASTER_PORT

SELECT rolname, rolsuper, rolinherit, rolcreaterole, rolcreatedb, rolcanlogin, rolreplication, rolbypassrls, rolconnlimit, (rolpassword != '') as pass_not_empty, rolvaliduntil FROM ux_authid WHERE rolname LIKE 'CREATE\_%' ORDER BY rolname;
SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE 'CREATE\_%' ORDER BY 1, 2;

\c - - - :WORKER_1_PORT

SELECT rolname, rolsuper, rolinherit, rolcreaterole, rolcreatedb, rolcanlogin, rolreplication, rolbypassrls, rolconnlimit, (rolpassword != '') as pass_not_empty, rolvaliduntil FROM ux_authid WHERE rolname LIKE 'CREATE\_%' ORDER BY rolname;
SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE 'CREATE\_%' ORDER BY 1, 2;

\c - - - :MASTER_PORT

-- test grants with distributed and non-distributed roles

SELECT master_remove_node('localhost', :WORKER_2_PORT);

CREATE ROLE dist_role_1 SUPERUSER;
CREATE ROLE dist_role_2;
CREATE ROLE dist_role_3;
CREATE ROLE dist_role_4;

SET uxmpp.enable_create_role_propagation TO OFF;

CREATE ROLE non_dist_role_1 SUPERUSER;
CREATE ROLE non_dist_role_2;
CREATE ROLE non_dist_role_3;
CREATE ROLE non_dist_role_4;

SET uxmpp.enable_create_role_propagation TO ON;

SET ROLE dist_role_1;

GRANT non_dist_role_1 TO non_dist_role_2;

SET uxmpp.enable_create_role_propagation TO OFF;

SET ROLE non_dist_role_1;

GRANT dist_role_1 TO dist_role_2;

RESET ROLE;

SET uxmpp.enable_create_role_propagation TO ON;

GRANT dist_role_3 TO non_dist_role_3;
GRANT non_dist_role_4 TO dist_role_4;

SELECT 1 FROM master_add_node('localhost', :WORKER_2_PORT);

SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE '%DIST\_%' ORDER BY 1, 2;
SELECT objid::regrole FROM ux_catalog.ux_dist_object WHERE classid='UX_AUTHID'::regclass::oid AND objid::regrole::text LIKE '%DIST\_%' ORDER BY 1;

\c - - - :WORKER_1_PORT
SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE '%DIST\_%' ORDER BY 1, 2;
SELECT rolname FROM ux_authid WHERE rolname LIKE '%DIST\_%' ORDER BY 1;

\c - - - :WORKER_2_PORT
SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE '%DIST\_%' ORDER BY 1, 2;
SELECT rolname FROM ux_authid WHERE rolname LIKE '%DIST\_%' ORDER BY 1;
\c - - - :MASTER_PORT

DROP ROLE dist_role_3, non_dist_role_3, dist_role_4, non_dist_role_4;

-- test grant with multiple mixed roles
CREATE ROLE dist_mixed_1;
CREATE ROLE dist_mixed_2;
CREATE ROLE dist_mixed_3;
CREATE ROLE dist_mixed_4;

SET uxmpp.enable_create_role_propagation TO OFF;

CREATE ROLE nondist_mixed_1;
CREATE ROLE nondist_mixed_2;

SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE '%DIST\_MIXED%' ORDER BY 1, 2;
SELECT objid::regrole FROM ux_catalog.ux_dist_object WHERE classid='UX_AUTHID'::regclass::oid AND objid::regrole::text LIKE '%DIST\_MIXED%' ORDER BY 1;
\c - - - :WORKER_1_PORT
SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE '%DIST\_MIXED%' ORDER BY 1, 2;
SELECT rolname FROM ux_authid WHERE rolname LIKE '%DIST\_MIXED%' ORDER BY 1;

\c - - - :MASTER_PORT

SELECT master_remove_node('localhost', :WORKER_2_PORT);
GRANT dist_mixed_1, dist_mixed_2, nondist_mixed_1 TO dist_mixed_3, dist_mixed_4, nondist_mixed_2;
SELECT 1 FROM master_add_node('localhost', :WORKER_2_PORT);

SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE '%DIST\_MIXED%' ORDER BY 1, 2;
SELECT objid::regrole FROM ux_catalog.ux_dist_object WHERE classid='UX_AUTHID'::regclass::oid AND objid::regrole::text LIKE '%DIST\_MIXED%' ORDER BY 1;
\c - - - :WORKER_1_PORT
SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE '%DIST\_MIXED%' ORDER BY 1, 2;
SELECT rolname FROM ux_authid WHERE rolname LIKE '%DIST\_MIXED%' ORDER BY 1;
\c - - - :WORKER_2_PORT
SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE '%DIST\_MIXED%' ORDER BY 1, 2;
SELECT rolname FROM ux_authid WHERE rolname LIKE '%DIST\_MIXED%' ORDER BY 1;

\c - - - :MASTER_PORT
DROP ROLE dist_mixed_1, dist_mixed_2, dist_mixed_3, dist_mixed_4, nondist_mixed_1, nondist_mixed_2;

-- test drop multiple roles with non-distributed roles

SELECT objid::regrole FROM ux_catalog.ux_dist_object WHERE classid='UX_AUTHID'::regclass::oid AND objid::regrole::text LIKE '%DIST%' ORDER BY 1;
SELECT rolname FROM ux_authid WHERE rolname LIKE '%DIST%' ORDER BY 1;

\c - - - :WORKER_1_PORT
SELECT rolname FROM ux_authid WHERE rolname LIKE '%DIST%' ORDER BY 1;
\c - - - :MASTER_PORT

DROP ROLE dist_role_1, non_dist_role_1, dist_role_2, non_dist_role_2;

SELECT objid::regrole FROM ux_catalog.ux_dist_object WHERE classid='UX_AUTHID'::regclass::oid AND objid::regrole::text LIKE '%DIST%' ORDER BY 1;
SELECT rolname FROM ux_authid WHERE rolname LIKE '%DIST%' ORDER BY 1;

\c - - - :WORKER_1_PORT
SELECT rolname FROM ux_authid WHERE rolname LIKE '%DIST%' ORDER BY 1;
\c - - - :MASTER_PORT

-- test alter part of create or alter role

SELECT master_remove_node('localhost', :WORKER_2_PORT);
DROP ROLE create_role, create_role_2;

\c - - - :WORKER_2_PORT
SELECT rolname, rolcanlogin FROM ux_authid WHERE rolname = 'CREATE_ROLE' OR rolname = 'CREATE_ROLE_2' ORDER BY rolname;

\c - - - :MASTER_PORT

CREATE ROLE create_role LOGIN;
SELECT 1 FROM master_add_node('localhost', :WORKER_2_PORT);
CREATE ROLE create_role_2 LOGIN;

\c - - - :WORKER_2_PORT
SELECT rolname, rolcanlogin FROM ux_authid WHERE rolname = 'CREATE_ROLE' OR rolname = 'CREATE_ROLE_2' ORDER BY rolname;

\c - - - :MASTER_PORT

-- test cascading grants

SET uxmpp.enable_create_role_propagation TO OFF;

CREATE ROLE nondist_cascade_1;
CREATE ROLE nondist_cascade_2;
CREATE ROLE nondist_cascade_3;

SET uxmpp.enable_create_role_propagation TO ON;

CREATE ROLE dist_cascade;

GRANT nondist_cascade_1 TO nondist_cascade_2;
GRANT nondist_cascade_2 TO nondist_cascade_3;

SELECT objid::regrole FROM ux_catalog.ux_dist_object WHERE classid='UX_AUTHID'::regclass::oid AND objid::regrole::text LIKE '%CASCADE%' ORDER BY 1;
SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE '%CASCADE%' ORDER BY 1, 2;
\c - - - :WORKER_1_PORT
SELECT rolname FROM ux_authid WHERE rolname LIKE '%CASCADE%' ORDER BY 1;
SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE '%CASCADE%' ORDER BY 1, 2;
\c - - - :MASTER_PORT

SELECT master_remove_node('localhost', :WORKER_2_PORT);

GRANT nondist_cascade_3 TO dist_cascade;

SELECT 1 FROM master_add_node('localhost', :WORKER_2_PORT);

SELECT objid::regrole FROM ux_catalog.ux_dist_object WHERE classid='UX_AUTHID'::regclass::oid AND objid::regrole::text LIKE '%CASCADE%' ORDER BY 1;
SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE '%CASCADE%' ORDER BY 1, 2;
\c - - - :WORKER_1_PORT
SELECT rolname FROM ux_authid WHERE rolname LIKE '%CASCADE%' ORDER BY 1;
SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE '%CASCADE%' ORDER BY 1, 2;
\c - - - :WORKER_2_PORT
SELECT rolname FROM ux_authid WHERE rolname LIKE '%CASCADE%' ORDER BY 1;
SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE '%CASCADE%' ORDER BY 1, 2;

\c - - - :MASTER_PORT
DROP ROLE create_role, create_role_2, create_group, create_group_2, create_user, create_user_2, create_role_with_nothing, create_role_sysid, "CREATE_ROLE'EDGE", "CREATE_ROLE""EDGE";


-- test grant non-existing roles

CREATE ROLE existing_role_1;
CREATE ROLE existing_role_2;
SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE '%EXISTING%' ORDER BY 1, 2;

GRANT existing_role_1, nonexisting_role_1 TO existing_role_2, nonexisting_role_2;

SELECT roleid::regrole::text AS role, member::regrole::text, grantor::regrole::text, admin_option FROM ux_auth_members WHERE roleid::regrole::text LIKE '%EXISTING%' ORDER BY 1, 2;


-- test drop non-existing roles
SELECT objid::regrole FROM ux_catalog.ux_dist_object WHERE classid='UX_AUTHID'::regclass::oid AND objid::regrole::text LIKE '%EXISTING%' ORDER BY 1;
SELECT rolname FROM ux_authid WHERE rolname LIKE '%EXISTING%' ORDER BY 1;
\c - - - :WORKER_1_PORT
SELECT rolname FROM ux_authid WHERE rolname LIKE '%EXISTING%' ORDER BY 1;
\c - - - :MASTER_PORT

DROP ROLE existing_role_1, existing_role_2, nonexisting_role_1, nonexisting_role_2;

SELECT objid::regrole FROM ux_catalog.ux_dist_object WHERE classid='UX_AUTHID'::regclass::oid AND objid::regrole::text LIKE '%EXISTING%' ORDER BY 1;
SELECT rolname FROM ux_authid WHERE rolname LIKE '%EXISTING%' ORDER BY 1;
\c - - - :WORKER_1_PORT
SELECT rolname FROM ux_authid WHERE rolname LIKE '%EXISTING%' ORDER BY 1;
\c - - - :MASTER_PORT

DROP ROLE IF EXISTS existing_role_1, existing_role_2, nonexisting_role_1, nonexisting_role_2;

SELECT objid::regrole FROM ux_catalog.ux_dist_object WHERE classid='UX_AUTHID'::regclass::oid AND objid::regrole::text LIKE '%EXISTING%' ORDER BY 1;
SELECT rolname FROM ux_authid WHERE rolname LIKE '%EXISTING%' ORDER BY 1;
\c - - - :WORKER_1_PORT
SELECT rolname FROM ux_authid WHERE rolname LIKE '%EXISTING%' ORDER BY 1;
\c - - - :MASTER_PORT
