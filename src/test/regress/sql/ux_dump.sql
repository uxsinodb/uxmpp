CREATE TEMPORARY TABLE output (line text);

CREATE SCHEMA dumper;
SET search_path TO 'dumper';

SET uxmpp.next_shard_id TO 2900000;
SET uxmpp.shard_replication_factor TO 1;

CREATE TABLE data (
	key int,
	value text
);
SELECT create_distributed_table('data', 'key');

COPY data FROM STDIN WITH (format csv, delimiter '|', escape '\');
1|{"this":"is","json":1}
2|{"$\"":9}
3|{"{}":"	"}
4|{}
\.

-- duplicate the data using ux_dump
\COPY output FROM PROGRAM 'ux_dump --quote-all-identifiers -h localhost -p 57636 -U uxdb -d regression -t dumper.data --data-only | uxsql -tAX -h localhost -p 57636 -U uxdb -d regression'

-- data should now appear twice
COPY data TO STDOUT;

CREATE TABLE simple_columnar(i INT, t TEXT) USING columnar;

INSERT INTO simple_columnar VALUES (1, 'one'), (2, 'two');

CREATE TABLE dist_columnar(i INT, t TEXT) USING columnar;

SELECT create_distributed_table('dist_columnar', 'i');

INSERT INTO dist_columnar VALUES (1000, 'one thousand'), (2000, 'two thousand');

-- go crazy with names
CREATE TABLE "weird.table" (
	"key," int primary key,
	"data.jsonb" jsonb,
	"?empty(" text default ''
);
SELECT create_distributed_table('"weird.table"', 'key,');
CREATE INDEX "weird.json_idx" ON "weird.table" USING GIN ("data.jsonb" jsonb_path_ops);

COPY "weird.table" ("key,", "data.jsonb") FROM STDIN WITH (format 'text');
1	{"weird":{"table":"{:"}}
2	{"?\\\"":[]}
\.

-- fast table dump with many options
COPY dumper."weird.table" ("data.jsonb", "?empty(")TO STDOUT WITH (format csv, force_quote ("?empty("), null 'null', delimiter '?', quote '_', header 1);

-- do a full ux_dump of the schema, use some weird quote/escape/delimiter characters to capture the full line
\COPY output FROM PROGRAM 'ux_dump -f results/ux_dump.tmp -h localhost -p 57636 -U uxdb -d regression -n dumper --quote-all-identifiers' WITH (format csv, delimiter '|', escape '^', quote '^')

-- drop the schema
DROP SCHEMA dumper CASCADE;

-- recreate the schema
\COPY (SELECT line FROM output WHERE line IS NOT NULL) TO PROGRAM 'uxsql -qtAX -h localhost -p 57636 -U uxdb -d regression -f results/ux_dump.tmp' WITH (format csv, delimiter '|', escape '^', quote '^')

-- redistribute the schema
SELECT create_distributed_table('data', 'key');
SELECT create_distributed_table('"weird.table"', 'key,');
SELECT create_distributed_table('dist_columnar', 'i');

-- check the table contents
COPY data (value) TO STDOUT WITH (format csv, force_quote *);
COPY dumper."weird.table" ("data.jsonb", "?empty(") TO STDOUT WITH (format csv, force_quote ("?empty("), null 'null', header true);

-- Check to be sure that the recreated table is still columnar.
\set is_columnar '(SELECT amname=''columnar'' from ux_am where relam=oid)'

SELECT :is_columnar AS check_columnar FROM ux_class WHERE oid='simple_columnar'::regclass;

COPY simple_columnar TO STDOUT;

SELECT :is_columnar AS check_columnar FROM ux_class WHERE oid='dist_columnar'::regclass;

COPY dist_columnar TO STDOUT;

SELECT indexname FROM ux_indexes WHERE tablename = 'weird.table' ORDER BY indexname;

DROP SCHEMA dumper CASCADE;

CREATE SCHEMA dumper;
CREATE TABLE data (
	key int,
	value text
);
SELECT create_distributed_table('data', 'key');
COPY data FROM STDIN WITH (format csv, delimiter '|', escape '\');
1|{"this":"is","json":1}
2|{"$\"":9}
3|{"{}":"	"}
4|{}
\.

-- run ux_dump on worker (which has shards)
\COPY output FROM PROGRAM 'UXAPPNAME=ux_dump ux_dump -f results/ux_dump.tmp -h localhost -p 57637 -U uxdb -d regression -n dumper --quote-all-identifiers'

-- restore ux_dump from worker via coordinator
DROP SCHEMA dumper CASCADE;
\COPY (SELECT line FROM output WHERE line IS NOT NULL) TO PROGRAM 'uxsql -qtAX -h localhost -p 57636 -U uxdb -d regression -f results/ux_dump.tmp'

-- check the tables (should not include shards)
SELECT tablename FROM ux_tables WHERE schemaname = 'dumper' ORDER BY 1;

DROP SCHEMA dumper CASCADE;
