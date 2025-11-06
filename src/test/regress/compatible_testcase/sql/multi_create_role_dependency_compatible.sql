-- Show that dependent user/role objects can be created safely
CREATE USER non_super_user_test_user;
CREATE SCHEMA role_dependency_schema;

CREATE TYPE role_dependency_schema.SUPERUSERS_TYPE AS (a int, b int);
GRANT CREATE ON SCHEMA role_dependency_schema to non_super_user_test_user;
GRANT USAGE ON SCHEMA role_dependency_schema to non_super_user_test_user;
GRANT USAGE ON TYPE role_dependency_schema.SUPERUSERS_TYPE TO non_super_user_test_user;

SET ROLE non_super_user_test_user;
CREATE TABLE role_dependency_schema.NON_SUPER_USER_TABLE(a int, b role_dependency_schema.SUPERUSERS_TYPE);
SELECT create_distributed_table('role_dependency_schema.NON_SUPER_USER_TABLE','A');

-- Show that table and superuser's type is marked as distributed
RESET ROLE;
SELECT ux_identify_object_as_address(classid, objid, objsubid) from ux_catalog.ux_dist_object where ux_identify_object_as_address(classid, objid, objsubid)::text like '%NON_SUPER_USER_TABLE%';
SELECT * FROM run_command_on_workers($$SELECT ux_identify_object_as_address(classid, objid, objsubid) from ux_catalog.ux_dist_object where ux_identify_object_as_address(classid, objid, objsubid)::text like '%NON_SUPER_USER_TABLE%';$$) ORDER BY 1,2;

SELECT ux_identify_object_as_address(classid, objid, objsubid) from ux_catalog.ux_dist_object where ux_identify_object_as_address(classid, objid, objsubid)::text like '%SUPERUSERS_TYPE%';
SELECT * FROM run_command_on_workers($$SELECT ux_identify_object_as_address(classid, objid, objsubid) from ux_catalog.ux_dist_object where ux_identify_object_as_address(classid, objid, objsubid)::text like '%SUPERUSERS_TYPE%';$$) ORDER BY 1,2;

DROP SCHEMA role_dependency_schema CASCADE;
