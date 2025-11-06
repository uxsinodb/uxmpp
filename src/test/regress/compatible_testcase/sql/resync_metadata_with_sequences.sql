CREATE SCHEMA resync_metadata_with_sequences;
SET search_path TO resync_metadata_with_sequences;

CREATE TABLE test_serial(a bigserial PRIMARY KEY);
SELECT create_distributed_table('TEST_SERIAL', 'A');

CREATE SEQUENCE myseq;
CREATE TABLE test_sequence(a bigint DEFAULT nextval('MYSEQ'));
SELECT create_distributed_table('TEST_SEQUENCE', 'A');

CREATE SEQUENCE myseq_ref;
CREATE TABLE test_serial_ref(a bigserial PRIMARY KEY, b bigint DEFAULT nextval('MYSEQ_REF'));
SELECT create_reference_table('TEST_SERIAL_REF');

INSERT INTO test_serial_ref VALUES(DEFAULT) RETURNING *;
INSERT INTO test_serial_ref VALUES(DEFAULT) RETURNING *;

SET client_min_messages TO ERROR;
SELECT 1 FROM uxmpp_add_node('localhost', :MASTER_PORT, GROUPID:=0);

CREATE SEQUENCE myseq_locl_to_dist;
CREATE TABLE test_local_to_dist(a bigserial PRIMARY KEY, b bigint DEFAULT nextval('MYSEQ_LOCL_TO_DIST'));
SELECT uxmpp_add_local_table_to_metadata('TEST_LOCAL_TO_DIST');
INSERT INTO test_local_to_dist VALUES(DEFAULT) RETURNING *;
INSERT INTO test_local_to_dist VALUES(DEFAULT) RETURNING *;

SET uxmpp.shard_replication_factor TO 1;
CREATE SEQUENCE other_id_seq;
CREATE TABLE sensors(
measureid bigserial,
other_id bigint DEFAULT nextval('OTHER_ID_SEQ'),
eventdatetime date) PARTITION BY RANGE(eventdatetime);

CREATE TABLE sensors_old PARTITION OF sensors FOR VALUES FROM ('2000-01-01') TO ('2020-01-01');
CREATE TABLE sensors_2020_01_01 PARTITION OF sensors FOR VALUES FROM ('2020-01-01') TO ('2020-02-01');
CREATE TABLE sensors_news PARTITION OF sensors FOR VALUES FROM ('2020-05-01') TO ('2025-01-01');
SELECT create_distributed_table('SENSORS', 'MEASUREID', COLOCATE_WITH:='NONE');

\c - - - :WORKER_1_PORT
SET search_path tO resync_metadata_with_sequences;

INSERT INTO test_serial VALUES(DEFAULT) RETURNING *;
INSERT INTO test_serial VALUES(DEFAULT) RETURNING *;

INSERT into test_sequence VALUES(DEFAULT) RETURNING *;
INSERT into test_sequence VALUES(DEFAULT) RETURNING *;

INSERT INTO test_local_to_dist VALUES(DEFAULT) RETURNING *;
INSERT INTO test_local_to_dist VALUES(DEFAULT) RETURNING *;

INSERT INTO test_serial_ref VALUES(DEFAULT) RETURNING *;
INSERT INTO test_serial_ref VALUES(DEFAULT) RETURNING *;

INSERT INTO sensors VALUES (DEFAULT, DEFAULT, '2010-01-01') RETURNING *;
INSERT INTO sensors_news VALUES (DEFAULT, DEFAULT, '2021-01-01') RETURNING *;

\c - - - :MASTER_PORT
SET client_min_messages TO ERROR;
SELECT 1 FROM uxmpp_activate_node('localhost', :WORKER_1_PORT);


\c - - - :WORKER_1_PORT
SET search_path tO resync_metadata_with_sequences;

-- can continue inserting with the existing sequence/serial
INSERT INTO test_serial VALUES(DEFAULT) RETURNING *;
INSERT INTO test_serial VALUES(DEFAULT) RETURNING *;

INSERT into test_sequence VALUES(DEFAULT) RETURNING *;
INSERT into test_sequence VALUES(DEFAULT) RETURNING *;

INSERT INTO test_local_to_dist VALUES(DEFAULT) RETURNING *;
INSERT INTO test_local_to_dist VALUES(DEFAULT) RETURNING *;

INSERT INTO test_serial_ref VALUES(DEFAULT) RETURNING *;
INSERT INTO test_serial_ref VALUES(DEFAULT) RETURNING *;

INSERT INTO sensors VALUES (DEFAULT, DEFAULT, '2010-01-01') RETURNING *;
INSERT INTO sensors_news VALUES (DEFAULT, DEFAULT, '2021-01-01') RETURNING *;

\c - - - :MASTER_PORT
SET search_path tO resync_metadata_with_sequences;
SELECT create_distributed_table('TEST_LOCAL_TO_DIST', 'A', COLOCATE_WITH:='NONE');

INSERT INTO test_local_to_dist VALUES(DEFAULT) RETURNING *;
INSERT INTO test_local_to_dist VALUES(DEFAULT) RETURNING *;

\c - - - :WORKER_1_PORT
SET search_path tO resync_metadata_with_sequences;

INSERT INTO test_local_to_dist VALUES(DEFAULT) RETURNING *;
INSERT INTO test_local_to_dist VALUES(DEFAULT) RETURNING *;

\c - - - :MASTER_PORT
SET search_path tO resync_metadata_with_sequences;

SELECT alter_distributed_table('TEST_LOCAL_TO_DIST', SHARD_COUNT:=6);

SET uxmpp.shard_replication_factor TO 1;
SELECT alter_distributed_table('SENSORS', SHARD_COUNT:=5);

INSERT INTO test_local_to_dist VALUES(DEFAULT) RETURNING *;
INSERT INTO test_local_to_dist VALUES(DEFAULT) RETURNING *;

INSERT INTO sensors VALUES (DEFAULT, DEFAULT, '2010-01-01') RETURNING *;
INSERT INTO sensors_news VALUES (DEFAULT, DEFAULT, '2021-01-01') RETURNING *;

\c - - - :WORKER_1_PORT
SET search_path tO resync_metadata_with_sequences;

INSERT INTO test_local_to_dist VALUES(DEFAULT) RETURNING *;
INSERT INTO test_local_to_dist VALUES(DEFAULT) RETURNING *;

INSERT INTO sensors VALUES (DEFAULT, DEFAULT, '2010-01-01') RETURNING *;
INSERT INTO sensors_news VALUES (DEFAULT, DEFAULT, '2021-01-01') RETURNING *;

\c - - - :MASTER_PORT
SET search_path tO resync_metadata_with_sequences;

DROP TABLE test_serial, test_sequence;

\c - - - :WORKER_1_PORT
SET search_path tO resync_metadata_with_sequences;

-- show that we only have the sequences left after
-- dropping the tables (e.g., bigserial is dropped)
select count(*) from ux_sequences where schemaname ilike '%RESYNC_METADATA_WITH_SEQUENCES%';

\c - - - :MASTER_PORT
SET client_min_messages TO ERROR;
SELECT 1 FROM uxmpp_remove_node('localhost', :MASTER_PORT);

DROP SCHEMA resync_metadata_with_sequences CASCADE;
