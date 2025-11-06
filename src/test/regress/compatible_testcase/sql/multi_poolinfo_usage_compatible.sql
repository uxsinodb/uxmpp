--
-- MULTI_POOLINFO_USAGE
--
-- Test pooler info logic
--
-- Test of ability to override host/port for a node
SET uxmpp.shard_replication_factor TO 1;
SET uxmpp.next_shard_id TO 20000000;

SELECT nodeid AS worker_1_id FROM ux_dist_node WHERE nodename = 'localhost' AND nodeport = :WORKER_1_PORT;
\gset
SELECT nodeid AS worker_2_id FROM ux_dist_node WHERE nodename = 'localhost' AND nodeport = :WORKER_2_PORT;
\gset

CREATE TABLE lotsa_connections (id integer, name text);
SELECT create_distributed_table('lotsa_connections', 'ID');

INSERT INTO lotsa_connections VALUES (1, 'user'), (2, 'user'), (3, 'user'), (4, 'user');

SELECT COUNT(*) FROM lotsa_connections;

-- put outright bad values
\set VERBOSITY terse
INSERT INTO ux_dist_poolinfo VALUES (:WORKER_1_ID, 'host=failhost'),
                                    (:WORKER_2_ID, 'port=9999');
\c

-- supress OS specific error message
DO LANGUAGE PLUXSQL $$
BEGIN
        BEGIN
                        SET LOCAL client_min_messages TO ERROR;
			SELECT COUNT(*) FROM lotsa_connections;
        EXCEPTION WHEN OTHERS THEN
                IF SQLERRM LIKE 'connection to the remote node%%' THEN
                       RAISE 'failed to execute select';
                END IF;
        END;
END;
$$;

-- "re-route" worker one to node two and vice-versa
DELETE FROM ux_dist_poolinfo;
INSERT INTO ux_dist_poolinfo VALUES (:WORKER_1_ID, 'port=' || :WORKER_2_PORT),
                                    (:WORKER_2_ID, 'port=' || :WORKER_1_PORT);
\c

-- this fails because the shards of one worker won't exist on the other and shards
-- are still looked up using the node name, not the effective connection host
INSERT INTO lotsa_connections VALUES (1, 'user'), (2, 'user'), (3, 'user'), (4, 'user');

-- tweak poolinfo to use 127.0.0.1 instead of localhost; should work!
DELETE FROM ux_dist_poolinfo;
INSERT INTO ux_dist_poolinfo VALUES (:WORKER_1_ID, 'host=127.0.0.1 port=' || :WORKER_1_PORT),
                                    (:WORKER_2_ID, 'host=127.0.0.1 port=' || :WORKER_2_PORT);
\c

DELETE FROM lotsa_connections;
DROP TABLE lotsa_connections;

DELETE FROM ux_dist_poolinfo;
