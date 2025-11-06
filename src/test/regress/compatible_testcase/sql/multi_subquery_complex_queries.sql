--
-- MULTI SUBQUERY COMPLEX QUERIES AIMS TO EXPAND EXISTING SUBQUERY PUSHDOWN
-- REGRESSION TESTS TO COVER MORE CAESES
-- THE TABLES THAT ARE USED DEPENDS TO MULTI_INSERT_SELECT_BEHAVIORAL_ANALYTICS_CREATE_TABLE.SQL
--

-- WE DON'T NEED SHARD ID SEQUENCE HERE, SO COMMENTED OUT TO PREVENT CONFLICTS WITH CONCURRENT TESTS
-- SET UXMPP.NEXT_SHARD_ID TO 1400000;

 --
 -- UNIONS AND JOINS MIXED
 --
SELECT ("FINAL_QUERY"."EVENT_TYPES") AS TYPES, COUNT(*) AS SUMOFEVENTTYPE
FROM
  ( SELECT *, RANDOM()
   FROM
     ( SELECT "T"."USER_ID", "T"."TIME", UNNEST("T"."COLLECTED_EVENTS") AS "EVENT_TYPES"
      FROM
        ( SELECT "T1"."USER_ID", MIN("T1"."TIME") AS "TIME", ARRAY_AGG(("T1"."EVENT") ORDER BY TIME ASC, EVENT DESC) AS COLLECTED_EVENTS
         FROM (
                 (SELECT
                    *
                  FROM
                   (SELECT
                      "EVENTS"."USER_ID", "EVENTS"."TIME", 0 AS EVENT
                    FROM
                      EVENTS_TABLE AS  "EVENTS"
                    WHERE
                      EVENT_TYPE IN (1, 2) ) EVENTS_SUBQUERY_1)
                 UNION
                 (SELECT
                    *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 1 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                      EVENT_TYPE IN (3, 4) ) EVENTS_SUBQUERY_2)
               UNION
                 (SELECT
                    *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 2 AS EVENT
                     FROM
                        EVENTS_TABLE AS  "EVENTS"
                     WHERE
                      EVENT_TYPE IN (5, 6) ) EVENTS_SUBQUERY_3)
                UNION
                  (SELECT
                      *
                   FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 3 AS EVENT
                     FROM
                      EVENTS_TABLE AS "EVENTS"
                     WHERE
                      EVENT_TYPE IN (1, 6)) EVENTS_SUBQUERY_4)) T1
         GROUP BY "T1"."USER_ID") AS T) "Q"
INNER JOIN
     (SELECT
        "USERS"."USER_ID"
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        VALUE_1 > 0 AND VALUE_1 < 4) AS T
    ON (T.USER_ID = Q.USER_ID)) AS FINAL_QUERY
GROUP BY
  TYPES
ORDER BY
  TYPES;

-- SAME QUERY WITH TARGET ENTRIES SHUFFLED INSIDE UNIONS
SELECT ("FINAL_QUERY"."EVENT_TYPES") AS TYPES, COUNT(*) AS SUMOFEVENTTYPE
FROM
  ( SELECT *, RANDOM()
   FROM
     ( SELECT "T"."USER_ID", "T"."TIME", UNNEST("T"."COLLECTED_EVENTS") AS "EVENT_TYPES"
      FROM
        ( SELECT "T1"."USER_ID", MIN("T1"."TIME") AS "TIME", ARRAY_AGG(("T1"."EVENT") ORDER BY TIME ASC, EVENT DESC) AS COLLECTED_EVENTS
         FROM (
                 (SELECT *
                  FROM
                   (SELECT
                          "EVENTS"."TIME", 0 AS EVENT, "EVENTS"."USER_ID"
                    FROM
                      EVENTS_TABLE AS  "EVENTS"
                    WHERE
                      EVENT_TYPE IN (1, 2) ) EVENTS_SUBQUERY_1)
                 UNION
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."TIME", 1 AS EVENT, "EVENTS"."USER_ID"
                     FROM
                      EVENTS_TABLE AS "EVENTS"
                     WHERE
                      EVENT_TYPE IN (3, 4) ) EVENTS_SUBQUERY_2)
               UNION
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."TIME", 2 AS EVENT, "EVENTS"."USER_ID"
                     FROM
                      EVENTS_TABLE AS  "EVENTS"
                     WHERE
                      EVENT_TYPE IN (5, 6) ) EVENTS_SUBQUERY_3)
               UNION
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."TIME", 3 AS EVENT, "EVENTS"."USER_ID"
                     FROM
                      EVENTS_TABLE AS "EVENTS"
                     WHERE
                      EVENT_TYPE IN (1, 6)) EVENTS_SUBQUERY_4)) T1
         GROUP BY "T1"."USER_ID") AS T) "Q"
INNER JOIN
     (SELECT
        "USERS"."USER_ID"
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        VALUE_1 > 0 AND VALUE_1 < 4) AS T
  ON (T.USER_ID = Q.USER_ID)) AS FINAL_QUERY
GROUP BY
  TYPES
ORDER BY
  TYPES;

-- SUPPORTED THROUGH RECURSIVE PLANNING SINCE EVENTS_SUBQUERY_2 DOESN'T HAVE PARTITION KEY ON THE TARGET LIST
-- WITHIN THE SHUFFLED TARGET LIST
SELECT ("FINAL_QUERY"."EVENT_TYPES") AS TYPES, COUNT(*) AS SUMOFEVENTTYPE
FROM
  ( SELECT *, RANDOM()
   FROM
     ( SELECT "T"."USER_ID", "T"."TIME", UNNEST("T"."COLLECTED_EVENTS") AS "EVENT_TYPES"
      FROM
        ( SELECT "T1"."USER_ID", MIN("T1"."TIME") AS "TIME", ARRAY_AGG(("T1"."EVENT") ORDER BY TIME ASC, EVENT DESC) AS COLLECTED_EVENTS
         FROM (
                 (SELECT *
                  FROM
                   (SELECT
                          "EVENTS"."TIME", 0 AS EVENT, "EVENTS"."USER_ID"
                    FROM
                      EVENTS_TABLE AS  "EVENTS"
                    WHERE
                      EVENT_TYPE IN (1, 2) ) EVENTS_SUBQUERY_1)
                 UNION
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."TIME", 1 AS EVENT, "EVENTS"."USER_ID" * 2
                     FROM
                      EVENTS_TABLE AS "EVENTS"
                     WHERE
                      EVENT_TYPE IN (3, 4) ) EVENTS_SUBQUERY_2)
               UNION
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."TIME", 2 AS EVENT, "EVENTS"."USER_ID"
                     FROM
                      EVENTS_TABLE AS  "EVENTS"
                     WHERE
                      EVENT_TYPE IN (5, 6) ) EVENTS_SUBQUERY_3)
               UNION
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."TIME", 3 AS EVENT, "EVENTS"."USER_ID"
                     FROM
                      EVENTS_TABLE AS "EVENTS"
                     WHERE
                      EVENT_TYPE IN (1, 6)) EVENTS_SUBQUERY_4)) T1
         GROUP BY "T1"."USER_ID") AS T) "Q"
INNER JOIN
     (SELECT
        "USERS"."USER_ID"
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        VALUE_1 > 0 AND VALUE_1 < 4) AS T
  ON (T.USER_ID = Q.USER_ID)) AS FINAL_QUERY
GROUP BY
  TYPES
ORDER BY
  TYPES;

-- SUPPORTED THROUGH RECURSIVE PLANNING SINCE EVENTS_SUBQUERY_2 DOESN'T HAVE PARTITION KEY ON THE TARGET LIST
SELECT ("FINAL_QUERY"."EVENT_TYPES") AS TYPES, COUNT(*) AS SUMOFEVENTTYPE
FROM
  ( SELECT *, RANDOM()
   FROM
     ( SELECT "T"."USER_ID", "T"."TIME", UNNEST("T"."COLLECTED_EVENTS") AS "EVENT_TYPES"
      FROM
        ( SELECT "T1"."USER_ID", MIN("T1"."TIME") AS "TIME", ARRAY_AGG(("T1"."EVENT") ORDER BY TIME ASC, EVENT DESC) AS COLLECTED_EVENTS
         FROM (
                 (SELECT *
                  FROM
                   (SELECT
                          "EVENTS"."TIME", 0 AS EVENT, "EVENTS"."USER_ID"
                    FROM
                      EVENTS_TABLE AS  "EVENTS"
                    WHERE
                      EVENT_TYPE IN (1, 2) ) EVENTS_SUBQUERY_1)
                 UNION
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."TIME", 1 AS EVENT, "EVENTS"."VALUE_2" AS USER_ID
                     FROM
                      EVENTS_TABLE AS "EVENTS"
                     WHERE
                      EVENT_TYPE IN (3, 4) ) EVENTS_SUBQUERY_2)
               UNION
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."TIME", 2 AS EVENT, "EVENTS"."USER_ID"
                     FROM
                      EVENTS_TABLE AS  "EVENTS"
                     WHERE
                      EVENT_TYPE IN (5, 6) ) EVENTS_SUBQUERY_3)
               UNION
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."TIME", 3 AS EVENT, "EVENTS"."USER_ID"
                     FROM
                      EVENTS_TABLE AS "EVENTS"
                     WHERE
                      EVENT_TYPE IN (1, 6)) EVENTS_SUBQUERY_4)) T1
         GROUP BY "T1"."USER_ID") AS T) "Q"
INNER JOIN
     (SELECT
        "USERS"."USER_ID"
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        VALUE_1 > 0 AND VALUE_1 < 4) AS T
  ON (T.USER_ID = Q.USER_ID)) AS FINAL_QUERY
GROUP BY
  TYPES
ORDER BY
  TYPES;

-- WE CAN SUPPORT ARBITRARY SUBQUERIES WITHIN UNIONS
SELECT ("FINAL_QUERY"."EVENT_TYPES") AS TYPES, COUNT(*) AS SUMOFEVENTTYPE
FROM
  ( SELECT
      *, RANDOM()
    FROM
     (SELECT
        "T"."USER_ID", "T"."TIME", UNNEST("T"."COLLECTED_EVENTS") AS "EVENT_TYPES"
      FROM
        ( SELECT
            "T1"."USER_ID", MIN("T1"."TIME") AS "TIME", ARRAY_AGG(("T1"."EVENT") ORDER BY TIME ASC, EVENT DESC) AS COLLECTED_EVENTS
          FROM (
                (SELECT
                    *
                 FROM
                   (SELECT
                          "EVENTS"."TIME", 0 AS EVENT, "EVENTS"."USER_ID"
                    FROM
                      EVENTS_TABLE AS "EVENTS"
                    WHERE
                      EVENT_TYPE IN (1, 2) ) EVENTS_SUBQUERY_1)
                UNION
                 (SELECT *
                  FROM
                    (
                          SELECT * FROM
                          (
                              SELECT
                                MAX("EVENTS"."TIME"),
                                0 AS EVENT,
                                "EVENTS"."USER_ID"
                              FROM
                                EVENTS_TABLE AS  "EVENTS", USERS_TABLE AS "USERS"
                              WHERE
                                EVENTS.USER_ID = USERS.USER_ID AND
                                EVENT_TYPE IN (1, 2)
                                GROUP BY   "EVENTS"."USER_ID"
                          ) AS EVENTS_SUBQUERY_5
                     ) EVENTS_SUBQUERY_2)
               UNION
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."TIME", 2 AS EVENT, "EVENTS"."USER_ID"
                     FROM
                        EVENTS_TABLE AS  "EVENTS"
                     WHERE
                      EVENT_TYPE IN (3, 4) ) EVENTS_SUBQUERY_3)
               UNION
                 (SELECT *
                  FROM
                    (SELECT
                       "EVENTS"."TIME", 3 AS EVENT, "EVENTS"."USER_ID"
                     FROM
                      EVENTS_TABLE AS "EVENTS"
                     WHERE
                      EVENT_TYPE IN (5, 6)) EVENTS_SUBQUERY_4)
                 ) T1
         GROUP BY "T1"."USER_ID") AS T) "Q"
INNER JOIN
     (SELECT
        "USERS"."USER_ID"
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        VALUE_1 > 0 AND VALUE_1 < 4) AS T
     ON (T.USER_ID = Q.USER_ID)) AS FINAL_QUERY
GROUP BY
  TYPES
ORDER BY
  TYPES;

SET UXMPP.ENABLE_REPARTITION_JOINS TO ON;
SET CLIENT_MIN_MESSAGES TO DEBUG1;

-- RECURSIVELY PLANNED SINCE EVENTS_SUBQUERY_5 IS NOT JOINED ON PARTITION KEY
SELECT ("FINAL_QUERY"."EVENT_TYPES") AS TYPES, COUNT(*) AS SUMOFEVENTTYPE
FROM
  ( SELECT
      *, RANDOM()
    FROM
     (SELECT
        "T"."USER_ID", "T"."TIME", UNNEST("T"."COLLECTED_EVENTS") AS "EVENT_TYPES"
      FROM
        ( SELECT
            "T1"."USER_ID", MIN("T1"."TIME") AS "TIME", ARRAY_AGG(("T1"."EVENT") ORDER BY TIME ASC, EVENT DESC) AS COLLECTED_EVENTS
          FROM (
                (SELECT
                    *
                 FROM
                   (SELECT
                          "EVENTS"."TIME", 0 AS EVENT, "EVENTS"."USER_ID"
                    FROM
                      EVENTS_TABLE AS "EVENTS"
                    WHERE
                      EVENT_TYPE IN (1, 2) ) EVENTS_SUBQUERY_1)
                UNION
                 (SELECT *
                  FROM
                    (
                          SELECT * FROM
                          (
                              SELECT
                                MAX("EVENTS"."TIME"),
                                0 AS EVENT,
                                "EVENTS"."USER_ID"
                              FROM
                                EVENTS_TABLE AS  "EVENTS", USERS_TABLE AS "USERS"
                              WHERE
                                EVENTS.USER_ID = USERS.VALUE_2 AND
                                EVENT_TYPE IN (1, 2)
                                GROUP BY   "EVENTS"."USER_ID"
                          ) AS EVENTS_SUBQUERY_5
                     ) EVENTS_SUBQUERY_2)
               UNION
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."TIME", 2 AS EVENT, "EVENTS"."USER_ID"
                     FROM
                        EVENTS_TABLE AS  "EVENTS"
                     WHERE
                      EVENT_TYPE IN (3, 4) ) EVENTS_SUBQUERY_3)
               UNION
                 (SELECT *
                  FROM
                    (SELECT
                       "EVENTS"."TIME", 3 AS EVENT, "EVENTS"."USER_ID"
                     FROM
                      EVENTS_TABLE AS "EVENTS"
                     WHERE
                      EVENT_TYPE IN (5, 6)) EVENTS_SUBQUERY_4)
                 ) T1
         GROUP BY "T1"."USER_ID") AS T) "Q"
INNER JOIN
     (SELECT
        "USERS"."USER_ID"
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        VALUE_1 > 0 AND VALUE_1 < 4) AS T
     ON (T.USER_ID = Q.USER_ID)) AS FINAL_QUERY
GROUP BY
  TYPES
ORDER BY
  TYPES;

RESET CLIENT_MIN_MESSAGES;
SET UXMPP.ENABLE_REPARTITION_JOINS TO OFF;

-- RECURSIVELY PLANNED SINCE THE JOIN IS NOT EQUI JOIN
SET CLIENT_MIN_MESSAGES TO DEBUG1;
SELECT ("FINAL_QUERY"."EVENT_TYPES") AS TYPES, COUNT(*) AS SUMOFEVENTTYPE
FROM
  ( SELECT *, RANDOM()
   FROM
     ( SELECT "T"."USER_ID", "T"."TIME", UNNEST("T"."COLLECTED_EVENTS") AS "EVENT_TYPES"
      FROM
        ( SELECT "T1"."USER_ID", MIN("T1"."TIME") AS "TIME", ARRAY_AGG(("T1"."EVENT") ORDER BY TIME ASC, EVENT DESC) AS COLLECTED_EVENTS
         FROM (
                 (SELECT
                    *
                  FROM
                   (SELECT
                      "EVENTS"."USER_ID", "EVENTS"."TIME", 0 AS EVENT
                    FROM
                      EVENTS_TABLE AS  "EVENTS"
                    WHERE
                      EVENT_TYPE IN (1, 2) ) EVENTS_SUBQUERY_1)
                 UNION
                 (SELECT
                    *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 1 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                      EVENT_TYPE IN (3, 4) ) EVENTS_SUBQUERY_2)
               UNION
                 (SELECT
                    *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 2 AS EVENT
                     FROM
                        EVENTS_TABLE AS  "EVENTS"
                     WHERE
                      EVENT_TYPE IN (5, 6) ) EVENTS_SUBQUERY_3)
                UNION
                  (SELECT
                      *
                   FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 3 AS EVENT
                     FROM
                      EVENTS_TABLE AS "EVENTS"
                     WHERE
                      EVENT_TYPE IN (4, 5)) EVENTS_SUBQUERY_4)) T1
         GROUP BY "T1"."USER_ID") AS T) "Q"
INNER JOIN
     (SELECT
        "USERS"."USER_ID"
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        VALUE_1 > 0 AND VALUE_1 < 4) AS T
    ON (T.USER_ID != Q.USER_ID)) AS FINAL_QUERY
GROUP BY
  TYPES
ORDER BY
  TYPES;
RESET CLIENT_MIN_MESSAGES;

-- NOT SUPPORTED SINCE SUBQUERY 3 INCLUDES A JOIN WITH NON-EQUI JOIN
SELECT ("FINAL_QUERY"."EVENT_TYPES") AS TYPES, COUNT(*) AS SUMOFEVENTTYPE
FROM
  ( SELECT *, RANDOM()
   FROM
     ( SELECT "T"."USER_ID", "T"."TIME", UNNEST("T"."COLLECTED_EVENTS") AS "EVENT_TYPES"
      FROM
        ( SELECT "T1"."USER_ID", MIN("T1"."TIME") AS "TIME", ARRAY_AGG(("T1"."EVENT") ORDER BY TIME ASC, EVENT DESC) AS COLLECTED_EVENTS
         FROM (
                 (SELECT
                    *
                  FROM
                   (SELECT
                      "EVENTS"."USER_ID", "EVENTS"."TIME", 0 AS EVENT
                    FROM
                      EVENTS_TABLE AS  "EVENTS"
                    WHERE
                      EVENT_TYPE IN (1, 2) ) EVENTS_SUBQUERY_1)
                 UNION
                 (SELECT
                    *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 1 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                      EVENT_TYPE IN (3, 4) ) EVENTS_SUBQUERY_2)
               UNION
                 (SELECT
                    *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 2 AS EVENT
                     FROM
                        EVENTS_TABLE AS  "EVENTS",  USERS_TABLE AS "USERS"
                     WHERE
                      EVENT_TYPE IN (5, 6)  AND USERS.USER_ID != EVENTS.USER_ID ) EVENTS_SUBQUERY_3)
                UNION
                  (SELECT
                      *
                   FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 3 AS EVENT
                     FROM
                      EVENTS_TABLE AS "EVENTS"
                     WHERE
                      EVENT_TYPE IN (4, 5)) EVENTS_SUBQUERY_4)) T1
         GROUP BY "T1"."USER_ID") AS T) "Q"
INNER JOIN
     (SELECT
        "USERS"."USER_ID"
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        VALUE_1 > 0 AND VALUE_1 < 4) AS T
    ON (T.USER_ID = Q.USER_ID)) AS FINAL_QUERY
GROUP BY
  TYPES
ORDER BY
  TYPES;

-- SIMILAR QUERY WITH MORE UNION STATEMENTS (TO ENABLE UNION TREE BECOME LARGER)
SELECT ("FINAL_QUERY"."EVENT_TYPES") AS TYPES, COUNT(*) AS SUMOFEVENTTYPE
FROM
  ( SELECT *, RANDOM()
   FROM
     ( SELECT "T"."USER_ID", "T"."TIME", UNNEST("T"."COLLECTED_EVENTS") AS "EVENT_TYPES"
      FROM
        ( SELECT "T1"."USER_ID", MIN("T1"."TIME") AS "TIME", ARRAY_AGG(("T1"."EVENT") ORDER BY TIME ASC, EVENT DESC) AS COLLECTED_EVENTS
         FROM (
                 (SELECT *
                  FROM
                   (SELECT
                      "EVENTS"."USER_ID", "EVENTS"."TIME", 0 AS EVENT
                    FROM
                      EVENTS_TABLE AS  "EVENTS"
                    WHERE
                      EVENT_TYPE IN (1, 2) ) EVENTS_SUBQUERY_1)
                UNION
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 1 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                       EVENT_TYPE IN (2, 3) ) EVENTS_SUBQUERY_2)
               UNION
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 2 AS EVENT
                     FROM
                        EVENTS_TABLE AS  "EVENTS"
                     WHERE
                        EVENT_TYPE IN (3, 4) ) EVENTS_SUBQUERY_3)
               UNION
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 3 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                        EVENT_TYPE IN (4, 5)) EVENTS_SUBQUERY_4)

                  UNION
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 4 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                        EVENT_TYPE IN (5, 6)) EVENTS_SUBQUERY_5)

                  UNION
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 5 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                        EVENT_TYPE IN (6, 1)) EVENTS_SUBQUERY_6)

                  UNION
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 6 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                        EVENT_TYPE IN (2, 5)) EVENTS_SUBQUERY_6)
                 ) T1
         GROUP BY "T1"."USER_ID") AS T) "Q"
INNER JOIN
     (SELECT "USERS"."USER_ID"
      FROM USERS_TABLE AS "USERS"
      WHERE VALUE_1 > 0 AND VALUE_1 < 4) AS T ON (T.USER_ID = Q.USER_ID)) AS FINAL_QUERY
GROUP BY TYPES
ORDER BY TYPES;


--
-- UNION ALL QUERIES
--
SELECT ("FINAL_QUERY"."EVENT_TYPES") AS TYPES, COUNT(*) AS SUMOFEVENTTYPE
FROM
  ( SELECT *, RANDOM()
   FROM
     ( SELECT "T"."USER_ID", "T"."TIME", UNNEST("T"."COLLECTED_EVENTS") AS "EVENT_TYPES"
      FROM
        ( SELECT "T1"."USER_ID", MIN("T1"."TIME") AS "TIME", ARRAY_AGG(("T1"."EVENT") ORDER BY TIME ASC, EVENT DESC) AS COLLECTED_EVENTS
         FROM (
                 (SELECT *
                  FROM
                   (SELECT
                      "EVENTS"."USER_ID", "EVENTS"."TIME", 0 AS EVENT
                    FROM
                      EVENTS_TABLE AS  "EVENTS"
                    WHERE
                      EVENT_TYPE IN (1, 2) ) EVENTS_SUBQUERY_1)
                UNION ALL
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 1 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                        EVENT_TYPE IN (3, 4) ) EVENTS_SUBQUERY_2)
               UNION ALL
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 2 AS EVENT
                     FROM
                        EVENTS_TABLE AS  "EVENTS"
                     WHERE
                        EVENT_TYPE IN (5, 6) ) EVENTS_SUBQUERY_3)
               UNION ALL
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 3 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                        EVENT_TYPE IN (6, 1)) EVENTS_SUBQUERY_4)) T1
         GROUP BY "T1"."USER_ID") AS T) "Q"
INNER JOIN
     (SELECT "USERS"."USER_ID"
      FROM USERS_TABLE AS "USERS"
      WHERE VALUE_1 > 0 AND VALUE_1 < 4) AS T ON (T.USER_ID = Q.USER_ID)) AS FINAL_QUERY
GROUP BY TYPES
ORDER BY TYPES;

-- SAME QUERY TARGET LIST ENTRIES SHUFFLED
SELECT ("FINAL_QUERY"."EVENT_TYPES") AS TYPES, COUNT(*) AS SUMOFEVENTTYPE
FROM
  ( SELECT *, RANDOM()
   FROM
     ( SELECT "T"."USER_ID", "T"."TIME", UNNEST("T"."COLLECTED_EVENTS") AS "EVENT_TYPES"
      FROM
        ( SELECT "T1"."USER_ID", MIN("T1"."TIME") AS "TIME", ARRAY_AGG(("T1"."EVENT") ORDER BY TIME ASC, EVENT DESC) AS COLLECTED_EVENTS
         FROM (
                 (SELECT *
                  FROM
                   (SELECT
                          "EVENTS"."TIME", 0 AS EVENT, "EVENTS"."USER_ID"
                    FROM
                      EVENTS_TABLE AS  "EVENTS"
                    WHERE
                      EVENT_TYPE IN (1, 2) ) EVENTS_SUBQUERY_1)
                UNION ALL
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."TIME", 1 AS EVENT, "EVENTS"."USER_ID"
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                        EVENT_TYPE IN (3, 4) ) EVENTS_SUBQUERY_2)
               UNION ALL
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."TIME", 2 AS EVENT, "EVENTS"."USER_ID"
                     FROM
                        EVENTS_TABLE AS  "EVENTS"
                     WHERE
                        EVENT_TYPE IN (5, 6) ) EVENTS_SUBQUERY_3)
               UNION ALL
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."TIME", 3 AS EVENT, "EVENTS"."USER_ID"
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                        EVENT_TYPE IN (1, 6)) EVENTS_SUBQUERY_4)) T1
         GROUP BY "T1"."USER_ID") AS T) "Q"
INNER JOIN
     (SELECT
        "USERS"."USER_ID"
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        VALUE_1 > 0 AND VALUE_1 < 4) AS T
ON (T.USER_ID = Q.USER_ID)) AS FINAL_QUERY
GROUP BY TYPES
ORDER BY TYPES;

-- SUPPORTED THROUGH RECURSIVE PLANNING SINCE SUBQUERY 3 DOES NOT HAVE PARTITION KEY
SELECT ("FINAL_QUERY"."EVENT_TYPES") AS TYPES, COUNT(*) AS SUMOFEVENTTYPE
FROM
  ( SELECT *, RANDOM()
   FROM
     ( SELECT "T"."USER_ID", "T"."TIME", UNNEST("T"."COLLECTED_EVENTS") AS "EVENT_TYPES"
      FROM
        ( SELECT "T1"."USER_ID", MIN("T1"."TIME") AS "TIME", ARRAY_AGG(("T1"."EVENT") ORDER BY TIME ASC, EVENT DESC) AS COLLECTED_EVENTS
         FROM (
                 (SELECT *
                  FROM
                   (SELECT
                      "EVENTS"."USER_ID", "EVENTS"."TIME", 0 AS EVENT
                    FROM
                      EVENTS_TABLE AS  "EVENTS"
                    WHERE
                      EVENT_TYPE IN (1, 2) ) EVENTS_SUBQUERY_1)
                UNION ALL
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 1 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                        EVENT_TYPE IN (3, 4) ) EVENTS_SUBQUERY_2)
               UNION ALL
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."VALUE_2", "EVENTS"."TIME", 2 AS EVENT
                     FROM
                        EVENTS_TABLE AS  "EVENTS"
                     WHERE
                        EVENT_TYPE IN (5, 6) ) EVENTS_SUBQUERY_3)
               UNION ALL
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 3 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                        EVENT_TYPE IN (1, 6)) EVENTS_SUBQUERY_4)) T1
         GROUP BY "T1"."USER_ID") AS T) "Q"
INNER JOIN
     (SELECT "USERS"."USER_ID"
      FROM USERS_TABLE AS "USERS"
      WHERE VALUE_1 > 0 AND VALUE_1 < 4) AS T ON (T.USER_ID = Q.USER_ID)) AS FINAL_QUERY
GROUP BY TYPES
ORDER BY TYPES;

-- SUPPORTED THROUGH RECURSIVE PLANNING SINCE EVENTS_SUBQUERY_4 DOES NOT HAVE PARTITION KEY ON THE
-- TARGET LIST
SELECT ("FINAL_QUERY"."EVENT_TYPES") AS TYPES, COUNT(*) AS SUMOFEVENTTYPE
FROM
  ( SELECT *, RANDOM()
   FROM
     ( SELECT "T"."USER_ID", "T"."TIME", UNNEST("T"."COLLECTED_EVENTS") AS "EVENT_TYPES"
      FROM
        ( SELECT "T1"."USER_ID", MIN("T1"."TIME") AS "TIME", ARRAY_AGG(("T1"."EVENT") ORDER BY TIME ASC, EVENT DESC) AS COLLECTED_EVENTS
         FROM (
                 (SELECT *
                  FROM
                   (SELECT
                          "EVENTS"."TIME", 0 AS EVENT, "EVENTS"."USER_ID"
                    FROM
                      EVENTS_TABLE AS  "EVENTS"
                    WHERE
                      EVENT_TYPE IN (1, 2) ) EVENTS_SUBQUERY_1)
                UNION ALL
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."TIME", 1 AS EVENT, "EVENTS"."USER_ID"
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                        EVENT_TYPE IN (3, 4) ) EVENTS_SUBQUERY_2)
               UNION ALL
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."TIME", 2 AS EVENT, "EVENTS"."USER_ID"
                     FROM
                        EVENTS_TABLE AS  "EVENTS"
                     WHERE
                        EVENT_TYPE IN (5, 6) ) EVENTS_SUBQUERY_3)
               UNION ALL
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."TIME", 3 AS EVENT, "EVENTS"."USER_ID" * 2
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                        EVENT_TYPE IN (1, 6)) EVENTS_SUBQUERY_4)) T1
         GROUP BY "T1"."USER_ID") AS T) "Q"
INNER JOIN
     (SELECT
        "USERS"."USER_ID"
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        VALUE_1 > 0 AND VALUE_1 < 4) AS T
ON (T.USER_ID = Q.USER_ID)) AS FINAL_QUERY
GROUP BY TYPES
ORDER BY TYPES;

-- UNION ALL WITH INNER AND LEFT JOINS
SELECT USER_ID, COUNT(*) AS CNT
FROM
  (SELECT FIRST_QUERY.USER_ID, RANDOM()
   FROM
     ( SELECT
        "T"."USER_ID", "T"."TIME", UNNEST("T"."COLLECTED_EVENTS") AS "EVENT_TYPES"
       FROM
        ( SELECT
            "T1"."USER_ID", MIN("T1"."TIME") AS "TIME", ARRAY_AGG(("T1"."EVENT") ORDER BY TIME ASC, EVENT DESC) AS COLLECTED_EVENTS
         FROM (
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 0 AS EVENT
                     FROM
                        EVENTS_TABLE AS  "EVENTS"
                     WHERE
                        EVENT_TYPE IN (1, 2) ) EVENTS_SUBQUERY_1)
               UNION ALL
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 1 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                        EVENT_TYPE IN (3, 4) ) EVENTS_SUBQUERY_2)
               UNION ALL
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 2 AS EVENT
                     FROM
                        EVENTS_TABLE AS  "EVENTS"
                     WHERE
                        EVENT_TYPE IN (5, 6) ) EVENTS_SUBQUERY_3)
               UNION ALL
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 3 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                        EVENT_TYPE IN (1, 6)) EVENTS_SUBQUERY_4)) T1
         GROUP BY "T1"."USER_ID") AS T) "FIRST_QUERY"
INNER JOIN
     (SELECT "T"."USER_ID"
      FROM
        (SELECT
            "USERS"."USER_ID"
         FROM
           USERS_TABLE AS "USERS"
        WHERE
          VALUE_1 > 0 AND VALUE_1 < 4) AS T
        LEFT OUTER JOIN
        (
          SELECT
            DISTINCT "EVENTS"."USER_ID" AS USER_ID
          FROM
            EVENTS_TABLE AS "EVENTS"
          WHERE
            EVENT_TYPE IN (0, 6)
          GROUP BY
            USER_ID
         ) AS T2
    ON (T2.USER_ID = T.USER_ID) WHERE T2.USER_ID IS NULL) AS SECOND_QUERY
  ON ("FIRST_QUERY".USER_ID = "SECOND_QUERY".USER_ID)) AS FINAL_QUERY
GROUP BY
  USER_ID ORDER BY CNT DESC, USER_ID DESC
LIMIT 10;

-- RECURSIVELY PLANNED SINCE THE JOIN BETWEEN T AND T2 IS NOT EQUI JOIN
-- UNION ALL WITH INNER AND LEFT JOINS
SET CLIENT_MIN_MESSAGES TO DEBUG1;
SELECT USER_ID, COUNT(*) AS CNT
FROM
  (SELECT FIRST_QUERY.USER_ID, RANDOM()
   FROM
     ( SELECT
        "T"."USER_ID", "T"."TIME", UNNEST("T"."COLLECTED_EVENTS") AS "EVENT_TYPES"
       FROM
        ( SELECT
            "T1"."USER_ID", MIN("T1"."TIME") AS "TIME", ARRAY_AGG(("T1"."EVENT") ORDER BY TIME ASC, EVENT DESC) AS COLLECTED_EVENTS
         FROM (
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 0 AS EVENT
                     FROM
                        EVENTS_TABLE AS  "EVENTS"
                     WHERE
                        EVENT_TYPE IN (1, 2) ) EVENTS_SUBQUERY_1)
               UNION ALL
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 1 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                        EVENT_TYPE IN (3, 4) ) EVENTS_SUBQUERY_2)
               UNION ALL
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 2 AS EVENT
                     FROM
                        EVENTS_TABLE AS  "EVENTS"
                     WHERE
                        EVENT_TYPE IN (5, 6) ) EVENTS_SUBQUERY_3)
               UNION ALL
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 3 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                        EVENT_TYPE IN (1, 6)) EVENTS_SUBQUERY_4)) T1
         GROUP BY "T1"."USER_ID") AS T) "FIRST_QUERY"
INNER JOIN
     (SELECT "T"."USER_ID"
      FROM
        (SELECT
            "USERS"."USER_ID"
         FROM
           USERS_TABLE AS "USERS"
        WHERE
          VALUE_1 > 0 AND VALUE_1 < 4) AS T
        LEFT OUTER JOIN
        (
          SELECT
            DISTINCT "EVENTS"."USER_ID" AS USER_ID
          FROM
            EVENTS_TABLE AS "EVENTS"
          WHERE
            EVENT_TYPE IN (0, 6)
          GROUP BY
            USER_ID
         ) AS T2
    ON (T2.USER_ID > T.USER_ID) WHERE T2.USER_ID IS NULL) AS SECOND_QUERY
  ON ("FIRST_QUERY".USER_ID = "SECOND_QUERY".USER_ID)) AS FINAL_QUERY
GROUP BY
  USER_ID ORDER BY CNT DESC, USER_ID DESC
LIMIT 10;

RESET CLIENT_MIN_MESSAGES;

 --
 -- UNION, INNER JOIN AND LEFT JOIN
 --
SELECT USER_ID, COUNT(*) AS CNT
FROM
  (SELECT FIRST_QUERY.USER_ID, RANDOM()
   FROM
     ( SELECT
        "T"."USER_ID", "T"."TIME", UNNEST("T"."COLLECTED_EVENTS") AS "EVENT_TYPES"
       FROM
        ( SELECT
            "T1"."USER_ID", MIN("T1"."TIME") AS "TIME", ARRAY_AGG(("T1"."EVENT") ORDER BY TIME ASC, EVENT DESC) AS COLLECTED_EVENTS
         FROM (
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 0 AS EVENT
                     FROM
                        EVENTS_TABLE AS  "EVENTS"
                     WHERE
                        EVENT_TYPE IN (1, 2) ) EVENTS_SUBQUERY_1)
               UNION
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 1 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                        EVENT_TYPE IN (3, 4) ) EVENTS_SUBQUERY_2)
               UNION
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 2 AS EVENT
                     FROM
                        EVENTS_TABLE AS  "EVENTS"
                     WHERE
                        EVENT_TYPE IN (5, 6) ) EVENTS_SUBQUERY_3)
               UNION
                 (SELECT *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 3 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                        EVENT_TYPE IN (1, 6)) EVENTS_SUBQUERY_4)) T1
         GROUP BY "T1"."USER_ID") AS T) "FIRST_QUERY"
INNER JOIN
     (SELECT "T"."USER_ID"
      FROM
        (SELECT
            "USERS"."USER_ID"
         FROM
           USERS_TABLE AS "USERS"
        WHERE
          VALUE_1 > 0 AND VALUE_1 < 4) AS T
        LEFT OUTER JOIN
        (
          SELECT
            DISTINCT "EVENTS"."USER_ID" AS USER_ID
          FROM
            EVENTS_TABLE AS "EVENTS"
          WHERE
            EVENT_TYPE IN (0, 6)
          GROUP BY
            USER_ID
         ) AS T2
    ON (T2.USER_ID = T.USER_ID) WHERE T2.USER_ID IS NULL) AS SECOND_QUERY
  ON ("FIRST_QUERY".USER_ID = "SECOND_QUERY".USER_ID)) AS FINAL_QUERY
GROUP BY
  USER_ID ORDER BY CNT DESC, USER_ID DESC
LIMIT 10;

-- SIMPLE LATERAL JOINS WITH GROUP BYS IN EACH SIDE
-- NEED TO SET SUBQUERY_PUSHDOWN DUE TO LIMIT FOR NEXT 2 QUERIES
SET UXMPP.SUBQUERY_PUSHDOWN TO ON;
SELECT *
FROM
  (SELECT "SOME_USERS_DATA".USER_ID, LASTSEEN
   FROM
     (SELECT USER_ID, MAX(TIME) AS LASTSEEN
      FROM
        (SELECT USER_ID, TIME
         FROM
           (SELECT
              USER_ID, TIME
            FROM
              EVENTS_TABLE AS "EVENTS"
            WHERE
              USER_ID > 1 AND USER_ID < 4) "EVENTS_1"
         ORDER BY
          TIME DESC
         LIMIT 1000) "RECENT_EVENTS_1"
      GROUP BY
        USER_ID
      ORDER BY
        MAX(TIME) DESC) "SOME_RECENT_USERS"
   JOIN LATERAL
     (SELECT
        "USERS".USER_ID
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        "USERS"."USER_ID" = "SOME_RECENT_USERS"."USER_ID" AND
        USERS.VALUE_2 > 1 AND USERS.VALUE_2 < 3
      LIMIT 1) "SOME_USERS_DATA"
    ON TRUE
   ORDER BY
    LASTSEEN DESC
   LIMIT 50) "SOME_USERS"
ORDER BY
  USER_ID
LIMIT 50;

-- SAME QUERY WITH SUBUQERY JOINS IN TOPMOST SELECT
SELECT "SOME_USERS_DATA".USER_ID, LASTSEEN
FROM
     (SELECT USER_ID, MAX(TIME) AS LASTSEEN
      FROM
        (SELECT USER_ID, TIME
         FROM
           (SELECT
              USER_ID, TIME
            FROM
              EVENTS_TABLE AS "EVENTS"
            WHERE
              USER_ID > 1 AND USER_ID < 4) "EVENTS_1"
         ORDER BY
           TIME DESC
         LIMIT 1000) "RECENT_EVENTS_1"
      GROUP BY
        USER_ID
      ORDER BY
        MAX(TIME) DESC) "SOME_RECENT_USERS"
   JOIN LATERAL
     (SELECT
        "USERS".USER_ID
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        "USERS"."USER_ID" = "SOME_RECENT_USERS"."USER_ID" AND
        USERS.VALUE_2 > 1 AND USERS.VALUE_2 < 3
      ORDER BY 1 LIMIT 1) "SOME_USERS_DATA"
     ON TRUE
ORDER BY
  USER_ID
LIMIT 50;

-- RESET SUBQUERY_PUSHDOWN
SET UXMPP.SUBQUERY_PUSHDOWN TO OFF;

-- MIXTURE OF RECURSIVELY PLANNED SUBQUERIES AND CORRELATED SUBQUERIES
SELECT "SOME_USERS_DATA".USER_ID, LASTSEEN
FROM
     (SELECT USER_ID, MAX(TIME) AS LASTSEEN
      FROM
        (SELECT USER_ID, TIME
         FROM
           (SELECT
              USER_ID, TIME
            FROM
              EVENTS_TABLE AS "EVENTS"
            WHERE
              USER_ID > 1 AND USER_ID < 4) "EVENTS_1"
         ORDER BY
           TIME DESC
         LIMIT 1000) "RECENT_EVENTS_1"
      GROUP BY
        USER_ID
      ORDER BY
        MAX(TIME) DESC) "SOME_RECENT_USERS"
   JOIN LATERAL
     (SELECT
        "USERS".USER_ID
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        "USERS"."VALUE_1" = "SOME_RECENT_USERS"."USER_ID" AND
        USERS.VALUE_2 > 1 AND USERS.VALUE_2 < 3
      ORDER BY 1 LIMIT 1) "SOME_USERS_DATA"
     ON TRUE
ORDER BY
  USER_ID
LIMIT 50;

SELECT "SOME_USERS_DATA".USER_ID, LASTSEEN
FROM
     (SELECT 2 * USER_ID AS USER_ID, MAX(TIME) AS LASTSEEN
      FROM
        (SELECT USER_ID, TIME
         FROM
           (SELECT
              USER_ID, TIME
            FROM
              EVENTS_TABLE AS "EVENTS"
            WHERE
              USER_ID > 1 AND USER_ID < 4) "EVENTS_1"
         ORDER BY
           TIME DESC
         LIMIT 1000) "RECENT_EVENTS_1"
      GROUP BY
        USER_ID
      ORDER BY
        MAX(TIME) DESC) "SOME_RECENT_USERS"
   JOIN LATERAL
     (SELECT
        "USERS".USER_ID
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        "USERS"."USER_ID" = "SOME_RECENT_USERS"."USER_ID" AND
        USERS.VALUE_2 > 1 AND USERS.VALUE_2 < 3
      ORDER BY 1 LIMIT 1) "SOME_USERS_DATA"
     ON TRUE
ORDER BY
  USER_ID
LIMIT 50;

-- LATERAL JOINS USED WITH INNER JOINS
SET UXMPP.SUBQUERY_PUSHDOWN TO ON;
SELECT USER_ID, LASTSEEN
FROM
  (SELECT
      "SOME_USERS_DATA".USER_ID, LASTSEEN
   FROM
     (SELECT
        FILTER_USERS_1.USER_ID, TIME AS LASTSEEN
      FROM
        (SELECT
            USER_WHERE_1_1.USER_ID
         FROM
           (SELECT
              "USERS"."USER_ID"
            FROM
              USERS_TABLE AS "USERS"
            WHERE
              USER_ID > 1 AND USER_ID < 3 AND VALUE_1 > 2) USER_WHERE_1_1
         INNER JOIN
           (SELECT
              "USERS"."USER_ID"
            FROM
              USERS_TABLE AS "USERS"
            WHERE
              USER_ID > 1 AND USER_ID < 3 AND VALUE_2 > 3) USER_WHERE_1_JOIN_1
           ON ("USER_WHERE_1_1".USER_ID = "USER_WHERE_1_JOIN_1".USER_ID))
        FILTER_USERS_1
      JOIN LATERAL
        (SELECT
            USER_ID, TIME
         FROM
          EVENTS_TABLE AS "EVENTS"
         WHERE
           USER_ID > 1 AND USER_ID < 3 AND
           USER_ID = FILTER_USERS_1.USER_ID
         ORDER BY
          TIME DESC
         LIMIT 1) "LAST_EVENTS_1"
        ON TRUE
      ORDER BY
        TIME DESC
      LIMIT 10) "SOME_RECENT_USERS"
   JOIN LATERAL
     (SELECT
        "USERS".USER_ID
      FROM
        USERS_TABLE  AS "USERS"
      WHERE
        "USERS"."USER_ID" = "SOME_RECENT_USERS"."USER_ID" AND
        "USERS"."VALUE_2" > 4
      ORDER BY 1 LIMIT 1) "SOME_USERS_DATA"
    ON TRUE
   ORDER BY
      LASTSEEN DESC
   LIMIT 10) "SOME_USERS"
ORDER BY
  USER_ID DESC, LASTSEEN DESC
LIMIT 10;

--
-- A SIMILAR QUERY WITH TOPMOST SELECT IS DROPPED
-- AND REPLACED BY AGGREGATION. NOTICE THE HEAVY USE OF LIMIT
--
SELECT "SOME_USERS_DATA".USER_ID, MAX(LASTSEEN), COUNT(*)
   FROM
     (SELECT
        FILTER_USERS_1.USER_ID, TIME AS LASTSEEN
      FROM
        (SELECT
            USER_WHERE_1_1.USER_ID
         FROM
           (SELECT
              "USERS"."USER_ID"
            FROM
              USERS_TABLE AS "USERS"
            WHERE
              USER_ID > 1 AND USER_ID < 3 AND VALUE_1 > 2) USER_WHERE_1_1
         INNER JOIN
           (SELECT
              "USERS"."USER_ID"
            FROM
              USERS_TABLE AS "USERS"
            WHERE
              USER_ID > 1 AND USER_ID < 3 AND VALUE_2 > 3) USER_WHERE_1_JOIN_1
           ON ("USER_WHERE_1_1".USER_ID = "USER_WHERE_1_JOIN_1".USER_ID)) FILTER_USERS_1
      JOIN LATERAL
        (SELECT
            USER_ID, TIME
         FROM
          EVENTS_TABLE AS "EVENTS"
         WHERE
          USER_ID > 1 AND USER_ID < 3 AND USER_ID = FILTER_USERS_1.USER_ID
         ORDER BY
          TIME DESC
         LIMIT 1) "LAST_EVENTS_1" ON TRUE
      ORDER BY TIME DESC
      LIMIT 10) "SOME_RECENT_USERS"
   JOIN LATERAL
     (SELECT
        "USERS".USER_ID
      FROM
        USERS_TABLE  AS "USERS"
      WHERE
        "USERS"."USER_ID" = "SOME_RECENT_USERS"."USER_ID" AND
        "USERS"."VALUE_2" > 4
      ORDER BY 1 LIMIT 1) "SOME_USERS_DATA" ON TRUE
GROUP BY 1
ORDER BY 2, 1 DESC
LIMIT 10;

SET UXMPP.SUBQUERY_PUSHDOWN TO OFF;

-- NOT SUPPORTED SINCE THE INNER JOIN IS NOT EQUI JOIN AND LATERAL JOIN PREVENTS RECURSIVE PLANNING
SET CLIENT_MIN_MESSAGES TO DEBUG2;
SELECT USER_ID, LASTSEEN
FROM
  (SELECT
      "SOME_USERS_DATA".USER_ID, LASTSEEN
   FROM
     (SELECT
        FILTER_USERS_1.USER_ID, TIME AS LASTSEEN
      FROM
        (SELECT
            USER_WHERE_1_1.USER_ID
         FROM
           (SELECT
              "USERS"."USER_ID"
            FROM
              USERS_TABLE AS "USERS"
            WHERE
              USER_ID > 1 AND USER_ID < 4 AND VALUE_1 > 2) USER_WHERE_1_1
         INNER JOIN
           (SELECT
              "USERS"."USER_ID"
            FROM
              USERS_TABLE AS "USERS"
            WHERE
              USER_ID > 1 AND USER_ID < 4  AND VALUE_2 > 3) USER_WHERE_1_JOIN_1
           ON ("USER_WHERE_1_1".USER_ID != "USER_WHERE_1_JOIN_1".USER_ID)) FILTER_USERS_1
      JOIN LATERAL
        (SELECT
            USER_ID, TIME
         FROM
          EVENTS_TABLE AS "EVENTS"
         WHERE
          USER_ID > 1 AND USER_ID < 4 AND USER_ID = FILTER_USERS_1.USER_ID
         ORDER BY
          TIME DESC
         LIMIT 1) "LAST_EVENTS_1" ON TRUE
      ORDER BY TIME DESC
      LIMIT 10) "SOME_RECENT_USERS"
   JOIN LATERAL
     (SELECT
        "USERS".USER_ID
      FROM
        USERS_TABLE  AS "USERS"
      WHERE
        "USERS"."USER_ID" = "SOME_RECENT_USERS"."USER_ID" AND
        "USERS"."VALUE_2" > 4
      ORDER BY 1 LIMIT 1) "SOME_USERS_DATA" ON TRUE
   ORDER BY
    LASTSEEN DESC
   LIMIT 10) "SOME_USERS"
ORDER BY
  USER_ID DESC, LASTSEEN DESC
LIMIT 10;


SET UXMPP.ENABLE_REPARTITION_JOINS TO ON;
SET CLIENT_MIN_MESSAGES TO DEBUG1;

-- RECURSIVELY PLANNER SINCE THE INNER JOIN IS NOT ON THE PARTITION KEY
SELECT USER_ID, LASTSEEN
FROM
  (SELECT
      "SOME_USERS_DATA".USER_ID, LASTSEEN
   FROM
     (SELECT
        FILTER_USERS_1.USER_ID, TIME AS LASTSEEN
      FROM
        (SELECT
            USER_WHERE_1_1.USER_ID
         FROM
           (SELECT
              "USERS"."USER_ID"
            FROM
              USERS_TABLE AS "USERS"
            WHERE
              USER_ID > 1 AND USER_ID < 4 AND VALUE_1 > 2) USER_WHERE_1_1
         INNER JOIN
           (SELECT
              "USERS"."USER_ID", "USERS"."VALUE_1"
            FROM
              USERS_TABLE AS "USERS"
            WHERE
              USER_ID > 1 AND USER_ID < 4 AND VALUE_2 > 3) USER_WHERE_1_JOIN_1
           ON ("USER_WHERE_1_1".USER_ID = "USER_WHERE_1_JOIN_1".VALUE_1)) FILTER_USERS_1
      JOIN LATERAL
        (SELECT
            USER_ID, TIME
         FROM
          EVENTS_TABLE AS "EVENTS"
         WHERE
          USER_ID > 1 AND USER_ID < 4 AND USER_ID = FILTER_USERS_1.USER_ID
         ORDER BY
          TIME DESC
         LIMIT 1) "LAST_EVENTS_1" ON TRUE
      ORDER BY TIME DESC
      LIMIT 10) "SOME_RECENT_USERS"
   JOIN LATERAL
     (SELECT
        "USERS".USER_ID
      FROM
        USERS_TABLE  AS "USERS"
      WHERE
        "USERS"."USER_ID" = "SOME_RECENT_USERS"."USER_ID" AND
        "USERS"."VALUE_2" > 4
      ORDER BY 1 LIMIT 1) "SOME_USERS_DATA" ON TRUE
   ORDER BY
    LASTSEEN DESC
   LIMIT 10) "SOME_USERS"
ORDER BY
  USER_ID DESC, LASTSEEN DESC
LIMIT 10;


SET UXMPP.ENABLE_REPARTITION_JOINS TO OFF;
RESET CLIENT_MIN_MESSAGES;

-- NOT SUPPORTED SINCE UPPER LATERAL JOIN IS NOT EQUI JOIN
SELECT USER_ID, LASTSEEN
FROM
  (SELECT
      "SOME_USERS_DATA".USER_ID, LASTSEEN
   FROM
     (SELECT
        FILTER_USERS_1.USER_ID, TIME AS LASTSEEN
      FROM
        (SELECT
            USER_WHERE_1_1.USER_ID
         FROM
           (SELECT
              "USERS"."USER_ID"
            FROM
              USERS_TABLE AS "USERS"
            WHERE
              USER_ID > 1 AND USER_ID < 3 AND VALUE_1 > 2) USER_WHERE_1_1
         INNER JOIN
           (SELECT
              "USERS"."USER_ID", "USERS"."VALUE_1"
            FROM
              USERS_TABLE AS "USERS"
            WHERE
              USER_ID > 1 AND USER_ID < 3 AND VALUE_2 > 3) USER_WHERE_1_JOIN_1
           ON ("USER_WHERE_1_1".USER_ID = "USER_WHERE_1_JOIN_1".USER_ID)) FILTER_USERS_1
      JOIN LATERAL
        (SELECT
            USER_ID, TIME
         FROM
          EVENTS_TABLE AS "EVENTS"
         WHERE
          USER_ID > 1 AND USER_ID < 3 AND USER_ID != FILTER_USERS_1.USER_ID
         ORDER BY
          TIME DESC
         LIMIT 1) "LAST_EVENTS_1" ON TRUE
      ORDER BY TIME DESC
      LIMIT 10) "SOME_RECENT_USERS"
   JOIN LATERAL
     (SELECT
        "USERS".USER_ID
      FROM
        USERS_TABLE  AS "USERS"
      WHERE
        "USERS"."USER_ID" = "SOME_RECENT_USERS"."USER_ID" AND
        "USERS"."VALUE_2" > 4
      LIMIT 1) "SOME_USERS_DATA" ON TRUE
   ORDER BY
    LASTSEEN DESC
   LIMIT 10) "SOME_USERS"
ORDER BY
  USER_ID DESC, LASTSEEN DESC
LIMIT 10;

-- COMPLEX LATERAL JOIN BETWEEN INNER JOIN AND CORRELATED SUBQUERY
SELECT USER_ID, LASTSEEN
FROM
  (SELECT
      "SOME_USERS_DATA".USER_ID, LASTSEEN
   FROM
     (SELECT
        FILTER_USERS_1.USER_ID, TIME AS LASTSEEN
      FROM
        (SELECT
            USER_WHERE_1_1.USER_ID
         FROM
           (SELECT
              "USERS"."USER_ID"
            FROM
              USERS_TABLE AS "USERS"
            WHERE
              USER_ID > 1 AND USER_ID < 3 AND VALUE_1 > 2) USER_WHERE_1_1
         INNER JOIN
           (SELECT
              "USERS"."USER_ID", "USERS"."VALUE_1"
            FROM
              USERS_TABLE AS "USERS"
            WHERE
              USER_ID > 1 AND USER_ID < 3 AND VALUE_2 > 3) USER_WHERE_1_JOIN_1
           ON ("USER_WHERE_1_1".USER_ID = "USER_WHERE_1_JOIN_1".USER_ID)) FILTER_USERS_1
      JOIN LATERAL
        (SELECT
            USER_ID, TIME
         FROM
          EVENTS_TABLE AS "EVENTS"
         WHERE
          USER_ID > 1 AND USER_ID < 3 AND USER_ID = FILTER_USERS_1.USER_ID
         ORDER BY
          TIME DESC
         LIMIT 1) "LAST_EVENTS_1" ON TRUE
      ORDER BY TIME DESC
      LIMIT 10) "SOME_RECENT_USERS"
   JOIN LATERAL
     (SELECT
        "USERS".USER_ID
      FROM
        USERS_TABLE  AS "USERS"
      WHERE
        "USERS"."VALUE_1" = "SOME_RECENT_USERS"."USER_ID" AND
        "USERS"."VALUE_2" > 4
      ORDER BY 1 LIMIT 1) "SOME_USERS_DATA" ON TRUE
   ORDER BY
    LASTSEEN DESC
   LIMIT 10) "SOME_USERS"
ORDER BY
  USER_ID DESC, LASTSEEN DESC
LIMIT 10;

-- NESTED INNER JOINS
SELECT
 COUNT(*) AS VALUE, "GENERATED_GROUP_FIELD"
 FROM
  (SELECT
      DISTINCT "PUSHEDDOWNQUERY"."REAL_USER_ID", "GENERATED_GROUP_FIELD"
    FROM
     (SELECT
        "EVENTQUERY"."REAL_USER_ID", "EVENTQUERY"."TIME", RANDOM(), ("EVENTQUERY"."VALUE_2") AS "GENERATED_GROUP_FIELD"
      FROM
        (SELECT
            *
         FROM
           (SELECT
              "EVENTS"."TIME", "EVENTS"."USER_ID", "EVENTS"."VALUE_2"
            FROM
              EVENTS_TABLE AS "EVENTS"
            WHERE
              USER_ID > 1 AND USER_ID < 4 AND EVENT_TYPE IN (4, 5) ) "TEMP_DATA_QUERIES"
            INNER  JOIN
           (SELECT
              USER_WHERE_1_1.REAL_USER_ID
            FROM
              (SELECT
                  "USERS"."USER_ID" AS REAL_USER_ID
               FROM
                USERS_TABLE AS "USERS"
               WHERE
                 USER_ID > 1 AND USER_ID < 4 AND VALUE_2 > 3 ) USER_WHERE_1_1
            INNER JOIN
              (SELECT
                  "USERS"."USER_ID"
               FROM
                USERS_TABLE AS "USERS"
               WHERE
                USER_ID > 1 AND USER_ID < 4 AND VALUE_3 > 3 ) USER_WHERE_1_JOIN_1
           ON ("USER_WHERE_1_1".REAL_USER_ID = "USER_WHERE_1_JOIN_1".USER_ID)) "USER_FILTERS_1"
      ON ("TEMP_DATA_QUERIES".USER_ID = "USER_FILTERS_1".REAL_USER_ID)) "EVENTQUERY") "PUSHEDDOWNQUERY") "PUSHEDDOWNQUERY"
GROUP BY
  "GENERATED_GROUP_FIELD"
ORDER BY
  GENERATED_GROUP_FIELD DESC, VALUE DESC;


SET UXMPP.ENABLE_REPARTITION_JOINS TO ON;
SET CLIENT_MIN_MESSAGES TO DEBUG1;

-- RECURSIVELY PLANNED SINCE THE FIRST INNER JOIN IS NOT ON THE PARTITION KEY
SELECT
 COUNT(*) AS VALUE, "GENERATED_GROUP_FIELD"
 FROM
  (SELECT
      DISTINCT "PUSHEDDOWNQUERY"."REAL_USER_ID", "GENERATED_GROUP_FIELD"
    FROM
     (SELECT
        "EVENTQUERY"."REAL_USER_ID", "EVENTQUERY"."TIME", RANDOM(), ("EVENTQUERY"."VALUE_2") AS "GENERATED_GROUP_FIELD"
      FROM
        (SELECT
            *
         FROM
           (SELECT
              "EVENTS"."TIME", "EVENTS"."USER_ID", "EVENTS"."VALUE_2"
            FROM
              EVENTS_TABLE AS "EVENTS"
            WHERE
              USER_ID > 1 AND USER_ID < 4 AND EVENT_TYPE IN (4, 5) ) "TEMP_DATA_QUERIES"
            INNER  JOIN
           (SELECT
              USER_WHERE_1_1.REAL_USER_ID
            FROM
              (SELECT
                  "USERS"."USER_ID" AS REAL_USER_ID
               FROM
                USERS_TABLE AS "USERS"
               WHERE
                 USER_ID > 1 AND USER_ID < 4 AND VALUE_2 > 3 ) USER_WHERE_1_1
            INNER JOIN
              (SELECT
                  "USERS"."USER_ID", "USERS"."VALUE_2"
               FROM
                USERS_TABLE AS "USERS"
               WHERE
                USER_ID > 1 AND USER_ID < 4 AND VALUE_3 > 3 ) USER_WHERE_1_JOIN_1
           ON ("USER_WHERE_1_1".REAL_USER_ID = "USER_WHERE_1_JOIN_1".VALUE_2)) "USER_FILTERS_1"
      ON ("TEMP_DATA_QUERIES".USER_ID = "USER_FILTERS_1".REAL_USER_ID)) "EVENTQUERY") "PUSHEDDOWNQUERY") "PUSHEDDOWNQUERY"
GROUP BY
  "GENERATED_GROUP_FIELD"
ORDER BY
  GENERATED_GROUP_FIELD DESC, VALUE DESC;

-- RECURSIVE PLANNING KICKED-IN SINCE THE NON-EQUI JOIN IS AMONG SUBQUERIES
SELECT
 COUNT(*) AS VALUE, "GENERATED_GROUP_FIELD"
 FROM
  (SELECT
      DISTINCT "PUSHEDDOWNQUERY"."REAL_USER_ID", "GENERATED_GROUP_FIELD"
    FROM
     (SELECT
        "EVENTQUERY"."REAL_USER_ID", "EVENTQUERY"."TIME", RANDOM(), ("EVENTQUERY"."VALUE_2") AS "GENERATED_GROUP_FIELD"
      FROM
        (SELECT
            *
         FROM
           (SELECT
              "EVENTS"."TIME", "EVENTS"."USER_ID", "EVENTS"."VALUE_2"
            FROM
              EVENTS_TABLE AS "EVENTS"
            WHERE
              USER_ID > 1 AND USER_ID < 4 AND EVENT_TYPE IN (4, 5) ) "TEMP_DATA_QUERIES"
            INNER  JOIN
           (SELECT
              USER_WHERE_1_1.REAL_USER_ID
            FROM
              (SELECT
                  "USERS"."USER_ID" AS REAL_USER_ID
               FROM
                USERS_TABLE AS "USERS"
               WHERE
                 USER_ID > 1 AND USER_ID < 4 AND VALUE_2 > 3 ) USER_WHERE_1_1
            INNER JOIN
              (SELECT
                  "USERS"."USER_ID", "USERS"."VALUE_2"
               FROM
                USERS_TABLE AS "USERS"
               WHERE
                USER_ID > 1 AND USER_ID < 4 AND VALUE_3 > 3 ) USER_WHERE_1_JOIN_1
           ON ("USER_WHERE_1_1".REAL_USER_ID >= "USER_WHERE_1_JOIN_1".USER_ID)) "USER_FILTERS_1"
      ON ("TEMP_DATA_QUERIES".USER_ID = "USER_FILTERS_1".REAL_USER_ID)) "EVENTQUERY") "PUSHEDDOWNQUERY") "PUSHEDDOWNQUERY"
GROUP BY
  "GENERATED_GROUP_FIELD"
ORDER BY
  GENERATED_GROUP_FIELD DESC, VALUE DESC;


SET UXMPP.ENABLE_REPARTITION_JOINS TO OFF;
RESET CLIENT_MIN_MESSAGES;

-- SINGLE LEVEL INNER JOINS
SELECT
  "VALUE_3", COUNT(*) AS CNT
FROM
	(SELECT
      "VALUE_3", "USER_ID",  RANDOM()
  	 FROM
    	(SELECT
          USERS_IN_SEGMENT_1.USER_ID, VALUE_3
         FROM
      		(SELECT
              USER_ID, VALUE_3 * 2 AS VALUE_3
        	 FROM
         		(SELECT
                USER_ID, VALUE_3
          		 FROM
           			(SELECT
                    "USERS"."USER_ID", VALUE_3
                 FROM
                  USERS_TABLE AS "USERS"
                 WHERE
                  USER_ID > 1 AND USER_ID < 4 AND VALUE_2 > 2
                ) SIMPLE_USER_WHERE_1
            ) ALL_BUCKETS_1
        ) USERS_IN_SEGMENT_1
        JOIN
        (SELECT
            "USERS"."USER_ID"
         FROM
          USERS_TABLE AS "USERS"
         WHERE
          USER_ID > 1 AND USER_ID < 4 AND VALUE_2 > 3
        ) SOME_USERS_DATA
        ON ("USERS_IN_SEGMENT_1".USER_ID = "SOME_USERS_DATA".USER_ID)
    ) SEGMENTALIAS_1) "TEMPQUERY"
GROUP BY "VALUE_3"
ORDER BY CNT, VALUE_3 DESC LIMIT 10;



SET UXMPP.ENABLE_REPARTITION_JOINS TO ON;
SET CLIENT_MIN_MESSAGES TO DEBUG1;

-- ALTHOUGH THERE IS NO COLUMN EQUALITY AT ALL
-- STILL RECURSIVE PLANNING PLANS "SOME_USERS_DATA"
-- AND THE QUERY BECOMES OK
SELECT
  "VALUE_3", COUNT(*) AS CNT
FROM
  (SELECT
      "VALUE_3", "USER_ID",  RANDOM()
     FROM
      (SELECT
          USERS_IN_SEGMENT_1.USER_ID, VALUE_3
         FROM
          (SELECT
              USER_ID, VALUE_3 * 2 AS VALUE_3
           FROM
            (SELECT
                USER_ID, VALUE_3
               FROM
                (SELECT
                    "USERS"."USER_ID", VALUE_3
                 FROM
                  USERS_TABLE AS "USERS"
                 WHERE
                  USER_ID > 1 AND USER_ID < 4 AND VALUE_2 > 2
                ) SIMPLE_USER_WHERE_1
            ) ALL_BUCKETS_1
        ) USERS_IN_SEGMENT_1
        JOIN
        (SELECT
            "USERS"."USER_ID"
         FROM
          USERS_TABLE AS "USERS"
         WHERE
          USER_ID > 1 AND USER_ID < 4 AND VALUE_2 > 3
        ) SOME_USERS_DATA
        ON (TRUE)
    ) SEGMENTALIAS_1) "TEMPQUERY"
GROUP BY "VALUE_3"
ORDER BY CNT, VALUE_3 DESC LIMIT 10;

SET UXMPP.ENABLE_REPARTITION_JOINS TO OFF;
RESET CLIENT_MIN_MESSAGES;

-- NESTED LATERAL JOINS
SET UXMPP.SUBQUERY_PUSHDOWN TO ON;
SELECT *
FROM
  (SELECT "SOME_USERS_DATA".USER_ID, "SOME_RECENT_USERS".VALUE_3
   FROM
     (SELECT
        FILTER_USERS_1.USER_ID, VALUE_3
      FROM
        (SELECT
            "USERS"."USER_ID"
         FROM
          USERS_TABLE AS "USERS"
         WHERE
          USER_ID > 1 AND USER_ID < 4 AND USERS.VALUE_2 = 2) FILTER_USERS_1
      JOIN LATERAL
        (SELECT
            USER_ID, VALUE_3
         FROM
          EVENTS_TABLE AS "EVENTS"
         WHERE
           USER_ID > 1 AND USER_ID < 4 AND
           ("EVENTS".USER_ID = "FILTER_USERS_1".USER_ID)
         ORDER BY
           VALUE_3 DESC
         LIMIT 1) "LAST_EVENTS_1" ON TRUE
      ORDER BY VALUE_3 DESC
      LIMIT 10) "SOME_RECENT_USERS"
   JOIN LATERAL
     (SELECT
        "USERS".USER_ID
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        "USERS"."USER_ID" = "SOME_RECENT_USERS"."USER_ID" AND
        USERS.VALUE_2 > 2
      LIMIT 1) "SOME_USERS_DATA" ON TRUE
   ORDER BY
    VALUE_3 DESC
LIMIT 10) "SOME_USERS"
ORDER BY
  VALUE_3 DESC, USER_ID ASC
LIMIT 10;

-- NESTED LATERAL JOIN AT TOP MOST LEVEL
SELECT "SOME_USERS_DATA".USER_ID, "SOME_RECENT_USERS".VALUE_3
FROM
	(SELECT
      FILTER_USERS_1.USER_ID, VALUE_3
     FROM
     	(SELECT
          "USERS"."USER_ID"
       FROM
        USERS_TABLE AS "USERS"
       WHERE
        USER_ID > 1 AND USER_ID < 4 AND USERS.VALUE_2 = 2
        ) FILTER_USERS_1
        JOIN LATERAL
        (SELECT
            USER_ID, VALUE_3
         FROM
          EVENTS_TABLE AS "EVENTS"
         WHERE
          USER_ID > 1 AND USER_ID < 4 AND
          ("EVENTS".USER_ID = "FILTER_USERS_1".USER_ID)
         ORDER BY
          VALUE_3 DESC
         LIMIT 1
        ) "LAST_EVENTS_1" ON TRUE
     ORDER BY VALUE_3 DESC
     LIMIT 10
   ) "SOME_RECENT_USERS"
   JOIN LATERAL
   (SELECT
      "USERS".USER_ID
    FROM
      USERS_TABLE AS "USERS"
    WHERE
      "USERS"."USER_ID" = "SOME_RECENT_USERS"."USER_ID" AND
      USERS.VALUE_2 > 2
    LIMIT 1
   ) "SOME_USERS_DATA" ON TRUE
ORDER BY
  VALUE_3 DESC, USER_ID ASC
LIMIT 10;

-- LONGER NESTED LATERAL JOINS
SELECT *
FROM
  (SELECT "SOME_USERS_DATA".USER_ID, "SOME_RECENT_USERS".VALUE_3
   FROM
     (SELECT FILTER_USERS_1.USER_ID, VALUE_3
      FROM
        (SELECT
            "USERS"."USER_ID"
         FROM
          USERS_TABLE AS "USERS"
         WHERE
          USER_ID > 1 AND USER_ID < 4 AND USERS.VALUE_2 = 2) FILTER_USERS_1
      JOIN LATERAL
        (SELECT
            USER_ID, VALUE_3
         FROM
          EVENTS_TABLE AS "EVENTS"
         WHERE
          USER_ID > 1 AND USER_ID < 4 AND
          ("EVENTS".USER_ID = "FILTER_USERS_1".USER_ID)
         ORDER BY
          VALUE_3 DESC
         LIMIT 1) "LAST_EVENTS_1" ON TRUE
      ORDER BY
        VALUE_3 DESC
      LIMIT 10) "SOME_RECENT_USERS"
   JOIN LATERAL
     (SELECT
        "USERS".USER_ID
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        "USERS"."USER_ID" = "SOME_RECENT_USERS"."USER_ID" AND
        USERS.VALUE_2 > 2
      LIMIT 1) "SOME_USERS_DATA" ON TRUE
   ORDER BY
    VALUE_3 DESC
   LIMIT 10) "SOME_USERS"
ORDER BY
  VALUE_3 DESC, USER_ID DESC
LIMIT 10;

-- LONGER NESTED LATERAL JOIN WTH TOP LEVEL JOIN
SELECT "SOME_USERS_DATA".USER_ID, "SOME_RECENT_USERS".VALUE_3
FROM
	(SELECT FILTER_USERS_1.USER_ID, VALUE_3
     FROM
     	(SELECT
          "USERS"."USER_ID"
       FROM
        USERS_TABLE AS "USERS"
       WHERE
        USER_ID > 1 AND USER_ID < 4 AND USERS.VALUE_2 = 2
        ) FILTER_USERS_1
        JOIN LATERAL
        (SELECT
            USER_ID, VALUE_3
         FROM
          EVENTS_TABLE AS "EVENTS"
         WHERE
          USER_ID > 1 AND USER_ID < 4
         AND
          ("EVENTS".USER_ID = "FILTER_USERS_1".USER_ID)
         ORDER BY
          VALUE_3 DESC
         LIMIT 1
        ) "LAST_EVENTS_1" ON TRUE
     ORDER BY VALUE_3 DESC
     LIMIT 10
    ) "SOME_RECENT_USERS"
    JOIN LATERAL
    (SELECT
        "USERS".USER_ID
     FROM
      USERS_TABLE AS "USERS"
     WHERE
      "USERS"."USER_ID" = "SOME_RECENT_USERS"."USER_ID" AND
      USERS.VALUE_2 > 2
     LIMIT 1
    ) "SOME_USERS_DATA" ON TRUE
ORDER BY VALUE_3 DESC, USER_ID DESC
LIMIT 10;

SET UXMPP.SUBQUERY_PUSHDOWN TO OFF;

-- LEFT JOINS USED WITH INNER JOINS
SELECT
COUNT(*) AS CNT, "GENERATED_GROUP_FIELD"
 FROM
  (SELECT
      "EVENTQUERY"."USER_ID", RANDOM(), GENERATED_GROUP_FIELD
   FROM
     (SELECT
        "MULTI_GROUP_WRAPPER_1".*, GENERATED_GROUP_FIELD, RANDOM()
      FROM
        (SELECT *
         FROM
           (SELECT
              "EVENTS"."TIME", "EVENTS"."USER_ID" AS EVENT_USER_ID
            FROM
              EVENTS_TABLE AS "EVENTS"
            WHERE
              USER_ID > 4) "TEMP_DATA_QUERIES"
           INNER JOIN
           (SELECT
              "USERS"."USER_ID"
            FROM
              USERS_TABLE AS "USERS"
            WHERE
              USER_ID > 4 AND VALUE_2 = 5) "USER_FILTERS_1"
           ON ("TEMP_DATA_QUERIES".EVENT_USER_ID = "USER_FILTERS_1".USER_ID)) AS "MULTI_GROUP_WRAPPER_1"
        LEFT JOIN
        (SELECT
            "USERS"."USER_ID" AS "USER_ID", VALUE_2 AS "GENERATED_GROUP_FIELD"
         FROM
          USERS_TABLE AS "USERS") "LEFT_GROUP_BY_1"
        ON ("LEFT_GROUP_BY_1".USER_ID = "MULTI_GROUP_WRAPPER_1".EVENT_USER_ID)) "EVENTQUERY") "PUSHEDDOWNQUERY"
  GROUP BY
    "GENERATED_GROUP_FIELD"
  ORDER BY
    CNT DESC, GENERATED_GROUP_FIELD ASC
  LIMIT 10;

-- SINGLE TABLE SUBQUERY, NO JOINS INVOLVED
SELECT
COUNT(*) AS CNT, USER_ID
FROM
  (SELECT
      "EVENTQUERY"."USER_ID", RANDOM()
   FROM
     (SELECT
        "EVENTS"."USER_ID"
      FROM
        EVENTS_TABLE "EVENTS"
      WHERE
        EVENT_TYPE IN (1, 2)) "EVENTQUERY") "PUSHEDDOWNQUERY"
GROUP BY
  "USER_ID"
ORDER BY
  CNT DESC, USER_ID DESC
LIMIT 10;

-- LATERAL JOINS IN THE NESTED MANNER
SET UXMPP.SUBQUERY_PUSHDOWN TO ON;
SELECT *
FROM
  (SELECT
      "SOME_USERS_DATA".USER_ID, VALUE_2
   FROM
     (SELECT USER_ID, MAX(VALUE_2) AS VALUE_2
      FROM
        (SELECT USER_ID, VALUE_2
         FROM
           (SELECT
              USER_ID, VALUE_2
            FROM
              EVENTS_TABLE AS "EVENTS"
            WHERE
              USER_ID > 1 AND USER_ID < 3) "EVENTS_1"
         ORDER BY
          VALUE_2 DESC
         LIMIT 10000) "RECENT_EVENTS_1"
      GROUP BY
        USER_ID
      ORDER BY
        MAX(VALUE_2) DESC) "SOME_RECENT_USERS"
   JOIN LATERAL
     (SELECT
        "USERS".USER_ID
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        "USERS"."USER_ID" = "SOME_RECENT_USERS"."USER_ID" AND
        VALUE_2 > 4
      LIMIT 1) "SOME_USERS_DATA" ON TRUE
   ORDER BY
    VALUE_2 DESC
   LIMIT 10) "SOME_USERS"
ORDER BY
    VALUE_2 DESC, USER_ID DESC
LIMIT 10;
SET UXMPP.SUBQUERY_PUSHDOWN TO OFF;

-- ON SIDE OF THE LATERAL JOIN CAN BE RECURSIVELY PLANNEN, THEN PUSHED DOWN
SELECT *
FROM
  (SELECT
      "SOME_USERS_DATA".USER_ID, VALUE_2
   FROM
     (SELECT USER_ID, MAX(VALUE_2) AS VALUE_2
      FROM
        (SELECT USER_ID, VALUE_2
         FROM
           (SELECT
              USER_ID, VALUE_2
            FROM
              EVENTS_TABLE AS "EVENTS"
            WHERE
              USER_ID > 1 AND USER_ID < 3) "EVENTS_1"
         ORDER BY
          VALUE_2 DESC
         LIMIT 10000) "RECENT_EVENTS_1"
      GROUP BY
        USER_ID
      ORDER BY
        MAX(VALUE_2) DESC) "SOME_RECENT_USERS"
   JOIN LATERAL
     (SELECT
        "USERS".USER_ID
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        "USERS"."VALUE_2" = "SOME_RECENT_USERS"."USER_ID" AND
        VALUE_2 > 4
      ORDER BY 1 LIMIT 1) "SOME_USERS_DATA" ON TRUE
   ORDER BY
    VALUE_2 DESC
   LIMIT 10) "SOME_USERS"
ORDER BY
    VALUE_2 DESC, USER_ID DESC
LIMIT 10;

-- LETS TEST SOME UNSUPPORTED SET OPERATIONS

-- NOT SUPPORTED SINCE WE USE INTERSECT
SELECT ("FINAL_QUERY"."EVENT_TYPES") AS TYPES, COUNT(*) AS SUMOFEVENTTYPE
FROM
  ( SELECT *, RANDOM()
   FROM
     ( SELECT "T"."USER_ID", "T"."TIME", UNNEST("T"."COLLECTED_EVENTS") AS "EVENT_TYPES"
      FROM
        ( SELECT "T1"."USER_ID", MIN("T1"."TIME") AS "TIME", ARRAY_AGG(("T1"."EVENT") ORDER BY TIME ASC, EVENT DESC) AS COLLECTED_EVENTS
         FROM (
                 (SELECT
                    *
                  FROM
                   (SELECT
                      "EVENTS"."USER_ID", "EVENTS"."TIME", 0 AS EVENT
                    FROM
                      EVENTS_TABLE AS  "EVENTS"
                    WHERE
                      EVENT_TYPE IN (1, 2) ) EVENTS_SUBQUERY_1)
                 UNION
                 (SELECT
                    *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 1 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                      EVENT_TYPE IN (3, 4) ) EVENTS_SUBQUERY_2)
               UNION
                 (SELECT
                    *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 2 AS EVENT
                     FROM
                        EVENTS_TABLE AS  "EVENTS"
                     WHERE
                      EVENT_TYPE IN (5, 6) ) EVENTS_SUBQUERY_3)
                INTERSECT
                  (SELECT
                      *
                   FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 3 AS EVENT
                     FROM
                      EVENTS_TABLE AS "EVENTS"
                     WHERE
                      EVENT_TYPE IN (4, 5)) EVENTS_SUBQUERY_4)) T1
         GROUP BY "T1"."USER_ID") AS T) "Q"
INNER JOIN
     (SELECT
        "USERS"."USER_ID"
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        VALUE_1 > 0 AND VALUE_1 < 4) AS T
    ON (T.USER_ID = Q.USER_ID)) AS FINAL_QUERY
GROUP BY
  TYPES
ORDER BY
  TYPES;

-- SUPPORTED THROUGH RECURSIVE PLANNING
SELECT ("FINAL_QUERY"."EVENT_TYPES") AS TYPES, COUNT(*) AS SUMOFEVENTTYPE
FROM
  ( SELECT *
   FROM
     ( SELECT "T"."USER_ID", "T"."TIME", UNNEST("T"."COLLECTED_EVENTS") AS "EVENT_TYPES"
      FROM
        ( SELECT "T1"."USER_ID", MIN("T1"."TIME") AS "TIME", ARRAY_AGG(("T1"."EVENT") ORDER BY TIME ASC, EVENT DESC) AS COLLECTED_EVENTS
         FROM (
                 (SELECT
                    *
                  FROM
                   (SELECT
                      "EVENTS"."USER_ID", "EVENTS"."TIME", 0 AS EVENT
                    FROM
                      EVENTS_TABLE AS  "EVENTS"
                    WHERE
                      EVENT_TYPE IN (1, 2) ) EVENTS_SUBQUERY_1)
                 UNION
                 (SELECT
                    *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 1 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                      EVENT_TYPE IN (3, 4) ) EVENTS_SUBQUERY_2)
               UNION
                 (SELECT
                    *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 2 AS EVENT
                     FROM
                        EVENTS_TABLE AS  "EVENTS"
                     WHERE
                      EVENT_TYPE IN (5, 6) ) EVENTS_SUBQUERY_3)
                UNION
                  (SELECT
                      *
                   FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 3 AS EVENT
                     FROM
                      EVENTS_TABLE AS "EVENTS"
                     WHERE
                      EVENT_TYPE IN (4, 5)) EVENTS_SUBQUERY_4) ORDER BY 1, 2 OFFSET 3) T1
         GROUP BY "T1"."USER_ID") AS T) "Q"
INNER JOIN
     (SELECT
        "USERS"."USER_ID"
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        VALUE_1 > 0 AND VALUE_1 < 4) AS T
    ON (T.USER_ID = Q.USER_ID)) AS FINAL_QUERY
GROUP BY
  TYPES
ORDER BY
  TYPES;

-- NOT SUPPORTED DUE TO NON RELATION RTE
SELECT ("FINAL_QUERY"."EVENT_TYPES") AS TYPES, COUNT(*) AS SUMOFEVENTTYPE
FROM
  ( SELECT *, RANDOM()
   FROM
     ( SELECT "T"."USER_ID", "T"."TIME", UNNEST("T"."COLLECTED_EVENTS") AS "EVENT_TYPES"
      FROM
        ( SELECT "T1"."USER_ID", MIN("T1"."TIME") AS "TIME", ARRAY_AGG(("T1"."EVENT") ORDER BY TIME ASC, EVENT DESC) AS COLLECTED_EVENTS
         FROM (
                 (SELECT
                    *
                  FROM
                   (SELECT
                      "EVENTS"."USER_ID", "EVENTS"."TIME", 0 AS EVENT
                    FROM
                      EVENTS_TABLE AS  "EVENTS"
                    WHERE
                      EVENT_TYPE IN (1, 2) ) EVENTS_SUBQUERY_1)
                 UNION
                 (SELECT
                    *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 1 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                      EVENT_TYPE IN (3, 4) ) EVENTS_SUBQUERY_2)
               UNION
                 (SELECT
                    *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 2 AS EVENT
                     FROM
                        EVENTS_TABLE AS  "EVENTS"
                     WHERE
                      EVENT_TYPE IN (5, 6) ) EVENTS_SUBQUERY_3)
                UNION
                  (SELECT
                      *
                   FROM
                    (SELECT
                        1 AS USER_ID, NOW(), 3 AS EVENT
                    ) EVENTS_SUBQUERY_4)) T1
         GROUP BY "T1"."USER_ID") AS T) "Q"
INNER JOIN
     (SELECT
        "USERS"."USER_ID"
      FROM
        USERS_TABLE AS "USERS"
      WHERE
        VALUE_1 > 0 AND VALUE_1 < 4) AS T
    ON (T.USER_ID = Q.USER_ID)) AS FINAL_QUERY
GROUP BY
  TYPES
ORDER BY
  TYPES;

-- SIMILAR TO THE ABOVE, BUT CONSTANT RTE IS ON THE RIGHT SIDE OF THE QUERY
SELECT ("FINAL_QUERY"."EVENT_TYPES") AS TYPES, COUNT(*) AS SUMOFEVENTTYPE
FROM
  ( SELECT *, RANDOM()
   FROM
     ( SELECT "T"."USER_ID", "T"."TIME", UNNEST("T"."COLLECTED_EVENTS") AS "EVENT_TYPES"
      FROM
        ( SELECT "T1"."USER_ID", MIN("T1"."TIME") AS "TIME", ARRAY_AGG(("T1"."EVENT") ORDER BY TIME ASC, EVENT DESC) AS COLLECTED_EVENTS
         FROM (
                 (SELECT
                    *
                  FROM
                   (SELECT
                      "EVENTS"."USER_ID", "EVENTS"."TIME", 0 AS EVENT
                    FROM
                      EVENTS_TABLE AS  "EVENTS"
                    WHERE
                      EVENT_TYPE IN (1, 2) ) EVENTS_SUBQUERY_1)
                 UNION
                 (SELECT
                    *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 1 AS EVENT
                     FROM
                        EVENTS_TABLE AS "EVENTS"
                     WHERE
                      EVENT_TYPE IN (3, 4) ) EVENTS_SUBQUERY_2)
               UNION
                 (SELECT
                    *
                  FROM
                    (SELECT
                        "EVENTS"."USER_ID", "EVENTS"."TIME", 2 AS EVENT
                     FROM
                        EVENTS_TABLE AS  "EVENTS"
                     WHERE
                      EVENT_TYPE IN (5, 6) ) EVENTS_SUBQUERY_3)
                UNION
                  (SELECT
                      *
                   FROM
                    (SELECT
                        1 AS USER_ID, NOW(), 3 AS EVENT
                    ) EVENTS_SUBQUERY_4)) T1
         GROUP BY "T1"."USER_ID") AS T) "Q"
INNER JOIN
     (SELECT 1 AS USER_ID) AS T
    ON (T.USER_ID = Q.USER_ID)) AS FINAL_QUERY
GROUP BY
  TYPES
ORDER BY
  TYPES;

-- WE'VE FIXED A BUG RELATED TO JOINS W/WOUT ALIAS
-- WHILE IMPLEMENTING TOP WINDOW FUNCTIONS
-- THUS ADDING SOME TESTS RELATED TO THAT (I.E., NEXT 3 TESTS)
WITH USERS_EVENTS AS
(
  SELECT
    USER_ID
  FROM
    USERS_TABLE
)
SELECT
  UID1,
  EVENT_TYPE,
  VALUE_2,
  VALUE_3
FROM (
  (SELECT
    USER_ID AS UID1
  FROM
    USERS_EVENTS
  ) USERS
  JOIN
    EVENTS_TABLE
  ON
    USERS.UID1 = EVENTS_TABLE.EVENT_TYPE
  ) A
ORDER BY
  1,2,3,4
LIMIT 5;

-- THE FOLLOWING QUERIES ARE ALMOST THE SAME,
-- THE ONLY DIFFERENCE IS THE FINAL GROUP BY
SELECT A.USER_ID, AVG(B.VALUE_2) AS SUBQUERY_AVG
FROM
  (SELECT
      USER_ID
   FROM
      USERS_TABLE
   WHERE
      (VALUE_1 > 2)
   GROUP BY
      USER_ID
   HAVING
      COUNT(DISTINCT VALUE_1) > 2
  ) AS A
  LEFT JOIN
  (SELECT
      DISTINCT ON (VALUE_2) VALUE_2 , USER_ID, VALUE_3
   FROM
      USERS_TABLE
   WHERE
      (VALUE_1 > 3)
   ORDER BY
      1,2,3
  ) AS B
  USING (USER_ID)
GROUP BY USER_ID
ORDER BY 1, 2;

-- SEE THE COMMENT FOR THE ABOVE QUERY
SELECT A.USER_ID, AVG(B.VALUE_2) AS SUBQUERY_AVG
FROM
  (SELECT
      USER_ID
   FROM
      USERS_TABLE
   WHERE
      (VALUE_1 > 2)
   GROUP BY
      USER_ID
   HAVING
      COUNT(DISTINCT VALUE_1) > 2
  ) AS A
  LEFT JOIN
  (SELECT
      DISTINCT ON (VALUE_2) VALUE_2 , USER_ID, VALUE_3
   FROM
      USERS_TABLE
   WHERE
      (VALUE_1 > 3)
   ORDER BY
      1,2,3
  ) AS B
  USING (USER_ID)
GROUP BY A.USER_ID
ORDER BY 1, 2;

-- QUERIES WHERE COLUMN ALIASES ARE USED
-- THE QUERY IS NOT VERY COMPLEX. JOIN IS GIVEN AN ALIAS WITH ALIASES
-- FOR EACH OUTPUT COLUMN
SELECT K1
FROM (
	SELECT K1, RANDOM()
	FROM (USERS_TABLE JOIN EVENTS_TABLE USING (USER_ID)) K (K1, K2, K3)) L
ORDER BY K1
LIMIT 5;

SELECT DISTINCT K1
FROM (
	SELECT K1, RANDOM()
	FROM (USERS_TABLE JOIN EVENTS_TABLE USING (USER_ID)) K (K1, K2, K3)) L
ORDER BY K1
LIMIT 5;

SELECT X1, X3, VALUE_2
FROM (USERS_TABLE U FULL JOIN EVENTS_TABLE E ON (U.USER_ID = E.USER_ID)) K(X1, X2, X3, X4, X5)
ORDER BY 1, 2, 3
LIMIT 5;

SELECT X1, X3, VALUE_2
FROM (USERS_TABLE U FULL JOIN EVENTS_TABLE E USING (USER_ID)) K(X1, X2, X3, X4, X5)
ORDER BY 1, 2, 3
LIMIT 5;

SELECT C_CUSTKEY
FROM  (USERS_TABLE LEFT OUTER JOIN EVENTS_TABLE ON (USERS_TABLE.USER_ID = EVENTS_TABLE.USER_ID)) AS TEST(C_CUSTKEY, C_NATIONKEY)
	INNER JOIN USERS_TABLE AS U2 ON (TEST.C_CUSTKEY = U2.USER_ID)
ORDER BY 1 DESC
LIMIT 10;

SELECT C_CUSTKEY, DATE_TRUNC('MINUTE', MAX(C_NATIONKEY))
FROM  (USERS_TABLE LEFT OUTER JOIN EVENTS_TABLE ON (USERS_TABLE.USER_ID = EVENTS_TABLE.USER_ID)) AS TEST(C_CUSTKEY, C_NATIONKEY)
	INNER JOIN USERS_TABLE AS U2 ON (TEST.C_CUSTKEY = U2.USER_ID)
GROUP BY 1
ORDER BY 2, 1
LIMIT 10;

SELECT C_CUSTKEY, DATE_TRUNC('MINUTE', MAX(C_NATIONKEY))
FROM  (USERS_TABLE LEFT OUTER JOIN EVENTS_TABLE ON (USERS_TABLE.USER_ID = EVENTS_TABLE.USER_ID)) AS TEST(C_CUSTKEY, C_NATIONKEY)
	INNER JOIN USERS_TABLE AS U2 ON (TEST.C_CUSTKEY = U2.USER_ID)
GROUP BY 1
HAVING EXTRACT(MINUTE FROM MAX(C_NATIONKEY))  >= 45
ORDER BY 2, 1
LIMIT 10;

SELECT USER_ID
FROM (USERS_TABLE JOIN EVENTS_TABLE USING (USER_ID)) AS TEST(USER_ID, C_NATIONKEY)
	FULL JOIN USERS_TABLE AS U2 USING (USER_ID)
ORDER BY 1 DESC
LIMIT 10;

-- NESTED JOINS
SELECT BAR, VALUE_3_TABLE.VALUE_3
FROM ((USERS_TABLE
      JOIN (EVENTS_TABLE INNER JOIN USERS_REFERENCE_TABLE FOO ON (EVENTS_TABLE.USER_ID = FOO.VALUE_2)) AS DEEPER_JOIN(USER_ID_DEEP)
     	ON (USERS_TABLE.USER_ID = DEEPER_JOIN.USER_ID_DEEP)) AS TEST(C_CUSTKEY, C_NATIONKEY)
		LEFT JOIN USERS_TABLE AS U2 ON (TEST.C_CUSTKEY = U2.USER_ID)) OUTER_TEST(BAR,FOO)

	JOIN LATERAL (SELECT VALUE_3 FROM EVENTS_TABLE WHERE USER_ID = BAR) AS VALUE_3_TABLE ON TRUE
GROUP BY 1,2
ORDER BY 2 DESC, 1 DESC
LIMIT 10;

-- LATERAL JOINS
SELECT BAR,
       VALUE_3_TABLE.VALUE_3
FROM ((USERS_TABLE
       JOIN (EVENTS_TABLE
             INNER JOIN USERS_REFERENCE_TABLE FOO ON (EVENTS_TABLE.USER_ID = FOO.VALUE_2)) AS DEEPER_JOIN(USER_ID_DEEP) ON (USERS_TABLE.USER_ID = DEEPER_JOIN.USER_ID_DEEP)) AS TEST(C_CUSTKEY, C_NATIONKEY)
      LEFT JOIN USERS_TABLE AS U2 ON (TEST.C_CUSTKEY = U2.USER_ID)) OUTER_TEST(BAR, FOO)
JOIN LATERAL
  (SELECT VALUE_3
   FROM EVENTS_TABLE
   WHERE USER_ID = BAR) AS VALUE_3_TABLE ON TRUE
GROUP BY 1, 2
ORDER BY 2 DESC, 1 DESC
LIMIT 10;

--JOINS INSIDE SUBQUERIES ARE THE SOURCES OF THE VALUES IN THE TARGET LIST:
SELECT BAR, FOO.VALUE_3, C_CUSTKEY, TEST_2.TIME_2 FROM
(
	SELECT BAR, VALUE_3_TABLE.VALUE_3, RANDOM()
	FROM ((USERS_TABLE
	      JOIN (EVENTS_TABLE INNER JOIN USERS_REFERENCE_TABLE FOO ON (EVENTS_TABLE.USER_ID = FOO.VALUE_2)) AS DEEPER_JOIN(USER_ID_DEEP)
	     	ON (USERS_TABLE.USER_ID = DEEPER_JOIN.USER_ID_DEEP)) AS TEST(C_CUSTKEY, C_NATIONKEY)
			LEFT JOIN USERS_TABLE AS U2 ON (TEST.C_CUSTKEY = U2.USER_ID)) OUTER_TEST(BAR,FOO)

		JOIN LATERAL (SELECT VALUE_3 FROM EVENTS_TABLE WHERE USER_ID = BAR) AS VALUE_3_TABLE ON TRUE
	GROUP BY 1,2
) AS FOO, (USERS_TABLE
	      JOIN (EVENTS_TABLE INNER JOIN USERS_REFERENCE_TABLE FOO ON (EVENTS_TABLE.USER_ID = FOO.VALUE_2)) AS DEEPER_JOIN_2(USER_ID_DEEP)
	     	ON (USERS_TABLE.USER_ID = DEEPER_JOIN_2.USER_ID_DEEP)) AS TEST_2(C_CUSTKEY, TIME_2) WHERE FOO.BAR = TEST_2.C_CUSTKEY
ORDER BY 2 DESC, 1 DESC, 3 DESC, 4 DESC
LIMIT 10;
