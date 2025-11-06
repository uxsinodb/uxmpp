--
-- MULTI_MULTIUSER_AUTH
--
-- Test authentication logic
--

-- We'll test different passwords for every user/host combo

\set alice_master_pw   mug-loth-oaf-mailman-languor
\set alice_worker_1_pw ratline-belabor-fatigue-chive-esdras
\set alice_worker_2_pw boogie-chick-asterisk-nevus-sonny
\set alice_fallback_pw :alice_worker_2_pw

\set bob_master_pw     nimbly-milepost-sandbag-cucumber-marksman
\set bob_worker_1_pw   triplex-royalty-warranty-stand-cheek
\set bob_worker_2_pw   omnibus-plectrum-comet-sneezy-ensile
\set bob_fallback_pw   :bob_worker_1_pw

SELECT nodeid AS WORKER_1_ID FROM ux_dist_node WHERE nodename = 'localhost' AND nodeport = :WORKER_1_PORT;
\gset
SELECT nodeid AS WORKER_2_ID FROM ux_dist_node WHERE nodename = 'localhost' AND nodeport = :WORKER_2_PORT;
\gset

-- alice is a superuser so she can update own password
CREATE USER ALICE PASSWORD :'alice_master_pw' SUPERUSER;
CREATE USER BOB   PASSWORD :'bob_master_pw';

-- note we enter a wrong password for Alice to test cache invalidation
INSERT INTO UX_DIST_AUTHINFO (nodeid, rolename, authinfo) VALUES
(-1,           'ALICE', 'password=' || :'alice_master_pw'),
(:WORKER_1_ID, 'ALICE', 'password=' || 'wrong_password'),
(0,            'ALICE', 'password=' || :'alice_fallback_pw'),
(-1,           'BOB',   'password=' || :'bob_master_pw'),
(0,            'BOB',   'password=' || :'bob_fallback_pw'),
(:WORKER_2_ID, 'BOB',   'password=' || :'bob_worker_2_pw');

\c - - - :WORKER_1_PORT
set uxmpp.enable_ddl_propagation to off;
ALTER ROLE ALICE PASSWORD :'alice_worker_1_pw' SUPERUSER;
ALTER ROLE BOB   PASSWORD :'bob_worker_1_pw';
reset uxmpp.enable_ddl_propagation;

-- note the wrong password for loopbacks here; task-tracker will fail
INSERT INTO UX_DIST_AUTHINFO (nodeid, rolename, authinfo) VALUES
(0, 'ALICE', 'password=dummy'),
(-1, 'ALICE', 'password=' || 'wrong_password'),
(-1, 'BOB',   'password=' || :'bob_worker_1_pw'),
(0, 'BOB', 'password=' || :'bob_worker_2_pw')
;

\c - - - :WORKER_2_PORT
set uxmpp.enable_ddl_propagation to off;
ALTER ROLE ALICE PASSWORD :'alice_worker_2_pw' SUPERUSER;
ALTER ROLE BOB   PASSWORD :'bob_worker_2_pw';
reset uxmpp.enable_ddl_propagation;

INSERT INTO UX_DIST_AUTHINFO (nodeid, rolename, authinfo) VALUES
(0, 'ALICE', 'password=dummy'),
(-1, 'ALICE', 'password=' || 'wrong_password'),
(-1, 'BOB',   'password=' || :'bob_worker_2_pw'),
(0, 'BOB', 'password=' || :'bob_worker_1_pw')
;

\c - - - :MASTER_PORT
-- build format strings to specify PW
SELECT format('user=%s host=localhost port=%s password=%s dbname=regression',
              'ALICE', :MASTER_PORT, :'alice_master_pw') AS ALICE_CONNINFO;
\gset
SELECT format('user=%s host=localhost port=%s password=%s dbname=regression',
              'BOB', :MASTER_PORT, :'bob_master_pw') AS BOB_CONNINFO;
\gset

GRANT ALL ON TABLE lineitem, orders, lineitem, customer, nation, part, supplier TO ALICE, BOB;

\c :ALICE_CONNINFO

-- router query (should break because of bad password)
-- INSERT INTO customer VALUES (12345, 'NAME', NULL, 5, 'PHONE', 123.45, 'SEGMENT', 'COMMENT');

-- fix alice's worker1 password ...
UPDATE UX_DIST_AUTHINFO
SET authinfo = ('password=' || :'alice_worker_1_pw')
WHERE nodeid = :WORKER_1_ID AND rolename = 'ALICE';

-- and try again because cache should clear, should
-- just get invalid constraint this time, no bad pw
INSERT INTO customer VALUES (12345, 'NAME', NULL, 5, 'PHONE', 123.45, 'SEGMENT', 'COMMENT');

SELECT o_orderstatus, sum(l_linenumber), avg(l_linenumber) FROM lineitem, orders
	WHERE l_orderkey = o_orderkey AND l_orderkey > 9030
	GROUP BY o_orderstatus
	HAVING sum(l_linenumber) > 1000
	ORDER BY o_orderstatus;

-- fix worker passwords, which should invalidate task tracker caches
\c - uxdb - :WORKER_1_PORT

UPDATE UX_DIST_AUTHINFO
SET authinfo = ('password=' || :'alice_worker_1_pw')
WHERE nodeid = -1 AND rolename = 'alice';

\c - uxdb - :WORKER_2_PORT

UPDATE UX_DIST_AUTHINFO
SET authinfo = ('password=' || :'alice_worker_2_pw')
WHERE nodeid = -1 AND rolename = 'alice';

\c :ALICE_CONNINFO
SELECT o_orderstatus, sum(l_linenumber), avg(l_linenumber) FROM lineitem, orders
	WHERE l_orderkey = o_orderkey AND l_orderkey > 9030
	GROUP BY o_orderstatus
	HAVING sum(l_linenumber) > 1000
	ORDER BY o_orderstatus;

-- adaptive query
RESET uxmpp.task_executor_type;
SELECT o_orderstatus, sum(l_linenumber), avg(l_linenumber) FROM lineitem, orders
	WHERE l_orderkey = o_orderkey AND l_orderkey > 9030
	GROUP BY o_orderstatus
	HAVING sum(l_linenumber) > 1000
	ORDER BY o_orderstatus;

-- create and distribute table
CREATE TABLE wonderland (id integer, name text);
SELECT create_distributed_table('WONDERLAND', 'ID');

-- copy
COPY wonderland FROM STDIN WITH (FORMAT 'CSV');
1,White Rabbit
2,Mad Hatter
3,Queen of Hearts
\.

SELECT COUNT(*) FROM wonderland;

DROP TABLE wonderland;

GRANT CREATE ON SCHEMA public TO bob;

\c :BOB_CONNINFO

-- bob can't change authinfo: not a superuser

DELETE FROM UX_DIST_AUTHINFO WHERE rolename = 'bob';

CREATE TABLE bob_lineitem (LIKE lineitem);

SELECT create_distributed_table('BOB_LINEITEM', 'L_ORDERKEY', 'HASH');
INSERT INTO bob_lineitem SELECT * FROM lineitem;

SET uxmpp.enable_repartition_joins TO ON;
SELECT count(*) > 1 from bob_lineitem b , lineitem l where b.l_orderkey = l.l_orderkey LIMIT 10;

SELECT COUNT(*) FROM bob_lineitem;

DROP TABLE bob_lineitem;
