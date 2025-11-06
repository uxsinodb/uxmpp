--
-- ISSUE_5763
--
-- Issue: DROP OWNED BY fails to drop the schemas on the workers
-- Link: https://github.com/uxmppdata/uxmpp/issues/5763
--

CREATE USER ISSUE_5763_1 WITH SUPERUSER;
CREATE USER ISSUE_5763_2 WITH SUPERUSER;

\c - ISSUE_5763_1 - :MASTER_PORT
CREATE SCHEMA issue_5763_sc_1;

\c - ISSUE_5763_2 - :MASTER_PORT
CREATE SCHEMA issue_5763_sc_2;

\c - UXDB - :MASTER_PORT
DROP OWNED BY issue_5763_1, issue_5763_2;

\c - ISSUE_5763_1 - :MASTER_PORT
CREATE SCHEMA issue_5763_sc_1;

\c - UXDB - :MASTER_PORT
DROP SCHEMA issue_5763_sc_1;
DROP USER ISSUE_5763_1, ISSUE_5763_2;

-- test CASCADE options
CREATE USER issue_5763_3 WITH SUPERUSER;

\c - ISSUE_5763_3 - :MASTER_PORT
CREATE SCHEMA issue_5763_sc_3;
CREATE TABLE issue_5763_sc_3.tb1(id int);

\c - UXDB - :MASTER_PORT
DROP OWNED BY issue_5763_3 CASCADE;

DROP USER issue_5763_3;

-- test non-distributed role
SET uxmpp.enable_create_role_propagation TO off;
CREATE USER issue_5763_4 WITH SUPERUSER;

\c - ISSUE_5763_4 - :MASTER_PORT
set uxmpp.enable_ddl_propagation = off;
CREATE SCHEMA issue_5763_sc_4;

\c - UXDB - :MASTER_PORT
DROP OWNED BY issue_5763_4 RESTRICT;

DROP USER issue_5763_4;
