--
-- ISSUE_5248
--
-- THIS TEST FILE HAS AN ALTERNATIVE OUTPUT BECAUSE OF THE CHANGE IN THE
-- BACKUP MODES OF UXDB. SPECIFICALLY, THERE IS A RENAMING
-- ISSUE: UX_STOP_BACKUP PRE UX15 VS UX_BACKUP_STOP UX15+
-- THE ALTERNATIVE OUTPUT CAN BE DELETED WHEN WE DROP SUPPORT FOR UX14
--
CREATE SCHEMA ISSUE_5248;
SET SEARCH_PATH TO ISSUE_5248;
SET UXMPP.SHARD_COUNT TO 4;
SET UXMPP.SHARD_REPLICATION_FACTOR TO 1;
SET UXMPP.NEXT_SHARD_ID TO 3013000;

SHOW SERVER_VERSION \gset
SELECT substring(:'server_version', '\d+')::INT >= 15 AS SERVER_VERSION_GE_15
\gset

CREATE TABLE COUNTRIES(
  ID SERIAL PRIMARY KEY
  , NAME TEXT
  , CODE VARCHAR(2) COLLATE "C" UNIQUE
);
INSERT INTO COUNTRIES(NAME, CODE) SELECT 'COUNTRY-'||I, I::TEXT FROM GENERATE_SERIES(10,99) I;
SELECT CREATE_REFERENCE_TABLE('COUNTRIES');

CREATE TABLE ORGS (
    ID BIGSERIAL PRIMARY KEY
  , NAME TEXT
  , CREATED_AT TIMESTAMPTZ DEFAULT NOW()
);
SELECT CREATE_DISTRIBUTED_TABLE('ORGS', 'ID');

CREATE TABLE USERS (
    ID BIGSERIAL
  , ORG_ID BIGINT REFERENCES ORGS(ID)
  , NAME TEXT
  , CREATED_AT TIMESTAMPTZ DEFAULT NOW()
  , COUNTRY_ID INT -- REFERENCES COUNTRIES(ID)
  , SCORE BIGINT GENERATED ALWAYS AS (ID + COUNTRY_ID) STORED
  , PRIMARY KEY (ORG_ID, ID)
);
SELECT CREATE_DISTRIBUTED_TABLE('USERS', 'ORG_ID');
ALTER TABLE USERS ADD CONSTRAINT FK_USER_COUNTRY FOREIGN KEY (COUNTRY_ID) REFERENCES COUNTRIES(ID);

CREATE TABLE ORDERS (
    ID BIGSERIAL
  , ORG_ID BIGINT REFERENCES ORGS(ID)
  , USER_ID BIGINT
  , PRICE INT
  , INFO JSONB
  , PRIMARY KEY (ORG_ID, ID)
  , FOREIGN KEY (ORG_ID, USER_ID) REFERENCES USERS(ORG_ID, ID)
);
SELECT CREATE_DISTRIBUTED_TABLE('ORDERS', 'ORG_ID');


CREATE TABLE EVENTS (
    ID BIGSERIAL NOT NULL
  , USER_ID BIGINT NOT NULL
  , ORG_ID BIGINT NOT NULL
  , EVENT_TIME TIMESTAMP NOT NULL DEFAULT NOW()
  , EVENT_TYPE INT NOT NULL DEFAULT 0
  , PAYLOAD JSONB
  , PRIMARY KEY (USER_ID, ID)
);
CREATE INDEX EVENT_TIME_IDX ON EVENTS USING BRIN (EVENT_TIME);
CREATE INDEX EVENT_JSON_IDX ON EVENTS USING GIN(PAYLOAD);
SELECT CREATE_DISTRIBUTED_TABLE('EVENTS', 'USER_ID'); -- ON PURPOSE DON'T COLLOCATE ON CORRECTLY ON ORG_ID

CREATE TABLE LOCAL_DATA(
  ID BIGSERIAL PRIMARY KEY
  , VAL INT DEFAULT ( (RANDOM()*100)::INT )
);

INSERT INTO ORGS(ID, NAME) SELECT  I,'ORG-'||I FROM GENERATE_SERIES(1,10) I;
INSERT INTO USERS(ID, NAME, ORG_ID, COUNTRY_ID) SELECT I,'USER-'||I, I+1, (I%90)+1  FROM GENERATE_SERIES(1,5) I;
INSERT INTO ORDERS(ID, ORG_ID, USER_ID, PRICE) SELECT I, ((I+1))+1 , I+1, I/100 FROM GENERATE_SERIES(1,2) I;
INSERT INTO EVENTS(ID, ORG_ID, USER_ID, EVENT_TYPE) SELECT I, ((I+1))+1 , I+1, I/100 FROM GENERATE_SERIES(1,10) I;
INSERT INTO LOCAL_DATA(ID) SELECT GENERATE_SERIES(1,10);


/*
 * TEST THAT WE DON'T GET A CRASH. SEE #5248.
 */
SELECT   SUBQ_3.C15 AS C0,
         SUBQ_3.C0  AS C1,
         SUBQ_3.C15 AS C2,
         SUBQ_0.C1  AS C3,
         UX_CATALOG.STRING_AGG( CAST(
                                      (
                                      SELECT TGARGS
                                      FROM   UX_CATALOG.UX_TRIGGER LIMIT 1 OFFSET 1) AS BYTEA), CAST(
                                                                                                      (
                                                                                                      SELECT MINIMUM_VALUE
                                                                                                      FROM   COLUMNAR.CHUNK LIMIT 1 OFFSET 5) AS BYTEA)) OVER (PARTITION BY SUBQ_3.C10 ORDER BY SUBQ_3.C12,SUBQ_0.C2) AS C4,
         SUBQ_0.C1                                                                                                                                                                                                    AS C5
FROM     (
                    SELECT     REF_1.ADDRESS                      AS C0,
                               REF_1.ERROR                        AS C1,
                               SAMPLE_0.NAME                      AS C2,
                               SAMPLE_2.TRFTOSQL                  AS C3
                    FROM       UX_CATALOG.UX_STATIO_ALL_SEQUENCES AS REF_0
                    INNER JOIN UX_CATALOG.UX_HBA_FILE_RULES       AS REF_1
                    ON         ((
                                                 SELECT UX_CATALOG.MAX(AGGNUMDIRECTARGS)
                                                 FROM   UX_CATALOG.UX_AGGREGATE) <= REF_0.BLKS_HIT)
                    INNER JOIN COUNTRIES  AS SAMPLE_0 TABLESAMPLE SYSTEM (6.4)
                    INNER JOIN LOCAL_DATA AS SAMPLE_1 TABLESAMPLE BERNOULLI (8)
                    ON         ((
                                                     TRUE)
                               OR         (
                                                     SAMPLE_0.NAME IS NOT NULL))
                    INNER JOIN UX_CATALOG.UX_TRANSFORM AS SAMPLE_2 TABLESAMPLE BERNOULLI (1.2)
                    INNER JOIN UX_CATALOG.UX_LANGUAGE  AS REF_2
                    ON         ((
                                                 SELECT SHARD_COST_FUNCTION
                                                 FROM   UX_CATALOG.UX_DIST_REBALANCE_STRATEGY LIMIT 1 OFFSET 1) IS NULL)
                    RIGHT JOIN UX_CATALOG.UX_INDEX AS SAMPLE_3 TABLESAMPLE SYSTEM (0.3)
                    ON         ((
                                                     CAST(NULL AS BPCHAR) ~<=~ CAST(NULL AS BPCHAR))
                               OR         ((
                                                                EXISTS
                                                                (
                                                                       SELECT SAMPLE_3.INDNKEYATTS        AS C0,
                                                                              SAMPLE_2.TRFLANG            AS C1,
                                                                              SAMPLE_2.TRFTYPE            AS C2
                                                                       FROM   UX_CATALOG.UX_STATISTIC_EXT AS SAMPLE_4 TABLESAMPLE BERNOULLI (8.6)
                                                                       WHERE  SAMPLE_2.TRFTYPE IS NOT NULL))
                                          AND        (
                                                                FALSE)))
                    ON         (
                                          EXISTS
                                          (
                                                 SELECT SAMPLE_0.ID           AS C0,
                                                        SAMPLE_3.INDISPRIMARY AS C1
                                                 FROM   ORGS           AS SAMPLE_5 TABLESAMPLE SYSTEM (5.3)
                                                 WHERE  FALSE))
                    ON         (
                                          CAST(NULL AS FLOAT8) >
                                          (
                                                 SELECT UX_CATALOG.AVG(ENUMSORTORDER)
                                                 FROM   UX_CATALOG.UX_ENUM) )
                    WHERE      CAST(COALESCE(
                               CASE
                                          WHEN REF_1.AUTH_METHOD ~>=~ REF_1.AUTH_METHOD THEN CAST(NULL AS PATH)
                                          ELSE CAST(NULL AS PATH)
                               END , CAST(NULL AS PATH)) AS PATH) = CAST(NULL AS PATH)) AS SUBQ_0,
         LATERAL
         (
                SELECT
                       (
                              SELECT UX_CATALOG.STDDEV(TOTAL_TIME)
                              FROM   UX_CATALOG.UX_STAT_USER_FUNCTIONS) AS C0,
                       SUBQ_0.C1                                        AS C1,
                       SUBQ_2.C0                                        AS C2,
                       SUBQ_0.C2                                        AS C3,
                       SUBQ_0.C0                                        AS C4,
                       CAST(COALESCE(SUBQ_2.C0, SUBQ_2.C0) AS TEXT)     AS C5,
                       SUBQ_2.C0                                        AS C6,
                       SUBQ_2.C1                                        AS C7,
                       SUBQ_2.C1                                        AS C8,
                       SUBQ_2.C1                                        AS C9,
                       SUBQ_0.C3                                        AS C10,
                       UX_CATALOG.UX_STAT_GET_DB_TEMP_FILES( CAST(
                                                                   (
                                                                   SELECT OBJOID
                                                                   FROM   UX_CATALOG.UX_DESCRIPTION LIMIT 1 OFFSET 1) AS OID)) AS C11,
                       SUBQ_0.C3                                                                                               AS C12,
                       SUBQ_2.C1                                                                                               AS C13,
                       SUBQ_0.C0                                                                                               AS C14,
                       SUBQ_0.C3                                                                                               AS C15,
                       SUBQ_0.C3                                                                                               AS C16,
                       SUBQ_0.C1                                                                                               AS C17,
                       SUBQ_0.C2                                                                                               AS C18
                FROM   (
                              SELECT SUBQ_1.C2                        AS C0,
                                     SUBQ_0.C3                        AS C1
                              FROM   INFORMATION_SCHEMA.ELEMENT_TYPES AS REF_3,
                                     LATERAL
                                     (
                                            SELECT SUBQ_0.C1            AS C0,
                                                   SAMPLE_6.INFO        AS C1,
                                                   SUBQ_0.C2            AS C2,
                                                   SUBQ_0.C3            AS C3,
                                                   REF_3.DOMAIN_DEFAULT AS C4,
                                                   SAMPLE_6.USER_ID     AS C5,
                                                   REF_3.COLLATION_NAME AS C6
                                            FROM   ORDERS        AS SAMPLE_6 TABLESAMPLE SYSTEM (3.8)
                                            WHERE  SAMPLE_6.PRICE = SAMPLE_6.ORG_ID LIMIT 58) AS SUBQ_1
                              WHERE  (
                                            SUBQ_1.C2 <= SUBQ_0.C2)
                              AND    (
                                            CAST(NULL AS LINE) ?-| CAST(NULL AS LINE)) LIMIT 59) AS SUBQ_2
                WHERE  CAST(COALESCE(UX_CATALOG.AGE( CAST(
                                                           (
                                                           SELECT UX_CATALOG.MAX(EVENT_TIME)
                                                           FROM   EVENTS) AS "TIMESTAMP")),
                       (
                              SELECT WRITE_LAG
                              FROM   UX_CATALOG.UX_STAT_REPLICATION LIMIT 1 OFFSET 3) ) AS "INTERVAL") >
                       (
                              SELECT UTC_OFFSET
                              FROM   UX_CATALOG.UX_TIMEZONE_NAMES LIMIT 1 OFFSET 4) LIMIT 91) AS SUBQ_3
\if :SERVER_VERSION_GE_15
WHERE    ux_catalog.ux_backup_stop() > cast(NULL AS record) limit 100;
\else
WHERE    ux_catalog.ux_stop_backup() > cast(NULL AS ux_lsn) limit 100;
\endif

SET CLIENT_MIN_MESSAGES TO WARNING;
DROP SCHEMA ISSUE_5248 CASCADE;
