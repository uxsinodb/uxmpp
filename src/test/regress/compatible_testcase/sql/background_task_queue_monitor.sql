CREATE SCHEMA background_task_queue_monitor;
SET search_path TO background_task_queue_monitor;
SET uxmpp.shard_count TO 4;
SET uxmpp.shard_replication_factor TO 1;
SET uxmpp.next_shard_id TO 3536400;

-- reset sequence values
ALTER SEQUENCE ux_dist_background_job_job_id_seq RESTART 1450000;
ALTER SEQUENCE ux_dist_background_task_task_id_seq RESTART 1450000;

-- create helper procedure to wait until given task is retried or timeout occurs
CREATE OR REPLACE PROCEDURE uxmpp_wait_task_until_retried(taskid bigint)
LANGUAGE pluxsql
AS $$
DECLARE
    retried boolean := false;
    loop_count int := 0;
BEGIN
    WHILE retried = false and loop_count < 20
    LOOP
        SELECT (retry_count IS NOT NULL) INTO retried FROM ux_dist_background_task WHERE task_id = taskid;
        PERFORM ux_sleep(1);
        LOOP_COUNT := LOOP_COUNT + 1;
        COMMIT;
    END LOOP;

    -- timeout if the task is not retried in 20 sec
    IF retried = false
    THEN
        RAISE WARNING 'Timeout while waiting for retrying task:%', taskid;
    END IF;
END;
$$;
--

ALTER SYSTEM SET uxmpp.background_task_queue_interval TO '1s';
SELECT ux_reload_conf();

CREATE TABLE results (a int);

-- TEST1
-- simple job that inserts 1 into results to show that query runs
SELECT a FROM results WHERE a = 1; -- verify result is not in there
INSERT INTO ux_dist_background_job (job_type, description) VALUES ('TEST_JOB', 'SIMPLE TEST TO VERIFY BACKGROUND EXECUTION') RETURNING job_id \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID, $job$ INSERT INTO background_task_queue_monitor.results VALUES ( 1 ); $job$) RETURNING task_id \gset
SELECT uxmpp_job_wait(:JOB_ID); -- wait for the job to be finished
SELECT a FROM results WHERE a = 1; -- verify result is there

-- TEST2
-- cancel a running job
INSERT INTO ux_dist_background_job (job_type, description) VALUES ('TEST_JOB','CANCELLING A TASK AFTER IT STARTED') RETURNING job_id \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID, $job$ SELECT ux_sleep(5); $job$) RETURNING task_id \gset

SELECT uxmpp_job_wait(:JOB_ID, desired_status => 'RUNNING');
SELECT uxmpp_job_cancel(:JOB_ID);
SELECT uxmpp_job_wait(:JOB_ID);

-- show that the status has been cancelled
SELECT state, NOT(started_at IS NULL) AS did_start FROM ux_dist_background_job WHERE job_id = :JOB_ID;
SELECT status, NOT(message = '') AS did_start FROM ux_dist_background_task WHERE job_id = :JOB_ID ORDER BY task_id ASC;

-- TEST3
-- test a failing task becomes runnable in the future again
-- we cannot fully test the backoff strategy currently as it is hard coded to take about 50 minutes.
INSERT INTO ux_dist_background_job (job_type, description) VALUES ('TEST_JOB', 'FAILURE TEST DUE TO DIVISION BY ZERO') RETURNING job_id \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID, $job$ SELECT 1/0; $job$) RETURNING task_id \gset

SELECT uxmpp_job_wait(:JOB_ID, desired_status => 'RUNNING');

CALL uxmpp_wait_task_until_retried(:TASK_ID); -- shows that we increased retry count for task after failure
SELECT status, pid, retry_count, NOT(message = '') AS has_message, (not_before > now()) AS scheduled_into_the_future FROM ux_dist_background_task WHERE job_id = :JOB_ID ORDER BY task_id ASC;

-- test cancelling a failed/retrying job
SELECT uxmpp_job_cancel(:JOB_ID);
SELECT uxmpp_job_wait(:JOB_ID);

SELECT state, NOT(started_at IS NULL) AS did_start FROM ux_dist_background_job WHERE job_id = :JOB_ID;
SELECT status, NOT(message = '') AS did_start FROM ux_dist_background_task WHERE job_id = :JOB_ID ORDER BY task_id ASC;


-- TEST4
-- test running two dependent tasks
TRUNCATE TABLE results;
BEGIN;
INSERT INTO ux_dist_background_job (job_type, description) VALUES ('TEST_JOB', 'SIMPLE TEST TO VERIFY BACKGROUND EXECUTION') RETURNING job_id \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID, $job$ INSERT INTO background_task_queue_monitor.results VALUES ( 5 ); $job$) RETURNING task_id AS TASK_ID1 \gset
INSERT INTO ux_dist_background_task (job_id, status, command) VALUES (:JOB_ID, 'BLOCKED', $job$ UPDATE background_task_queue_monitor.results SET a = a * 7; $job$) RETURNING task_id AS TASK_ID2 \gset
INSERT INTO ux_dist_background_task (job_id, status, command) VALUES (:JOB_ID, 'BLOCKED', $job$ UPDATE background_task_queue_monitor.results SET a = a + 13; $job$) RETURNING task_id AS TASK_ID3 \gset
INSERT INTO ux_dist_background_task_depend (job_id, task_id, depends_on) VALUES (:JOB_ID, :TASK_ID2, :TASK_ID1);
INSERT INTO ux_dist_background_task_depend (job_id, task_id, depends_on) VALUES (:JOB_ID, :TASK_ID3, :TASK_ID2);
COMMIT;

SELECT uxmpp_job_wait(:JOB_ID); -- wait for the job to be finished
SELECT a FROM results;

-- TEST5
-- test running two dependent tasks, with a failing task that we cancel
TRUNCATE TABLE results;
BEGIN;
INSERT INTO ux_dist_background_job (job_type, description) VALUES ('TEST_JOB', 'SIMPLE TEST TO VERIFY BACKGROUND EXECUTION') RETURNING job_id \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID, $job$ INSERT INTO background_task_queue_monitor.results VALUES ( 5 ); $job$) RETURNING task_id AS TASK_ID1 \gset
INSERT INTO ux_dist_background_task (job_id, status, command) VALUES (:JOB_ID, 'BLOCKED', $job$ SELECT 1/0; $job$) RETURNING task_id AS TASK_ID2 \gset
INSERT INTO ux_dist_background_task (job_id, status, command) VALUES (:JOB_ID, 'BLOCKED', $job$ UPDATE background_task_queue_monitor.results SET a = a + 13; $job$) RETURNING task_id AS TASK_ID3 \gset
INSERT INTO ux_dist_background_task_depend (job_id, task_id, depends_on) VALUES (:JOB_ID, :TASK_ID2, :TASK_ID1);
INSERT INTO ux_dist_background_task_depend (job_id, task_id, depends_on) VALUES (:JOB_ID, :TASK_ID3, :TASK_ID2);
COMMIT;

SELECT uxmpp_job_wait(:JOB_ID, desired_status => 'RUNNING'); -- wait for the job to be running, and possibly hitting a failure
CALL uxmpp_wait_task_until_retried(:TASK_ID2); -- shows that we increased retry count for task after failure

SELECT uxmpp_job_cancel(:JOB_ID);
SELECT uxmpp_job_wait(:JOB_ID); -- wait for the job to be cancelled
SELECT state, NOT(started_at IS NULL) AS did_start FROM ux_dist_background_job WHERE job_id = :JOB_ID;
SELECT status, NOT(message = '') AS did_start FROM ux_dist_background_task WHERE job_id = :JOB_ID ORDER BY task_id ASC;

-- TEST6
-- verify that we do not allow parallel task executors more than uxmpp.max_background_task_executors(4 by default)
BEGIN;
INSERT INTO ux_dist_background_job (job_type, description) VALUES ('TEST_JOB', 'SIMPLE TEST TO VERIFY MAX PARALLEL BACKGROUND EXECUTION') RETURNING job_id AS job_id1 \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID1, $job$ SELECT ux_sleep(5); $job$) RETURNING task_id AS task_id1 \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID1, $job$ SELECT ux_sleep(5); $job$) RETURNING task_id AS task_id2 \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID1, $job$ SELECT ux_sleep(5); $job$) RETURNING task_id AS task_id3 \gset
INSERT INTO ux_dist_background_job (job_type, description) VALUES ('TEST_JOB', 'SIMPLE TEST TO VERIFY MAX PARALLEL BACKGROUND EXECUTION') RETURNING job_id AS job_id2 \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID2, $job$ SELECT ux_sleep(5); $job$) RETURNING task_id AS task_id4 \gset
INSERT INTO ux_dist_background_job (job_type, description) VALUES ('TEST_JOB', 'SIMPLE TEST TO VERIFY MAX PARALLEL BACKGROUND EXECUTION') RETURNING job_id AS job_id3 \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID3, $job$ SELECT ux_sleep(5); $job$) RETURNING task_id AS task_id5 \gset
COMMIT;

SELECT uxmpp_task_wait(:TASK_ID1, desired_status => 'RUNNING');
SELECT uxmpp_task_wait(:TASK_ID2, desired_status => 'RUNNING');
SELECT uxmpp_task_wait(:TASK_ID3, desired_status => 'RUNNING');
SELECT uxmpp_task_wait(:TASK_ID4, desired_status => 'RUNNING');
SELECT uxmpp_task_wait(:TASK_ID5, desired_status => 'RUNNABLE');

SELECT job_id, task_id, status FROM ux_dist_background_task
    WHERE task_id IN (:TASK_ID1, :TASK_ID2, :TASK_ID3, :TASK_ID4, :TASK_ID5)
    ORDER BY job_id, task_id; -- show that last task is not running but ready to run(runnable)

SELECT uxmpp_job_cancel(:JOB_ID2); -- when a job with 1 task is cancelled, the last runnable task will be running
SELECT uxmpp_job_wait(:JOB_ID2); -- wait for the job to be cancelled
SELECT uxmpp_job_wait(:JOB_ID3, desired_status => 'RUNNING');
SELECT job_id, task_id, status FROM ux_dist_background_task
    WHERE task_id IN (:TASK_ID1, :TASK_ID2, :TASK_ID3, :TASK_ID4, :TASK_ID5)
    ORDER BY job_id, task_id;  -- show that last task is running

SELECT uxmpp_job_cancel(:JOB_ID1);
SELECT uxmpp_job_cancel(:JOB_ID3);
SELECT uxmpp_job_wait(:JOB_ID1);
SELECT uxmpp_job_wait(:JOB_ID3);
SELECT job_id, task_id, status FROM ux_dist_background_task
    WHERE task_id IN (:TASK_ID1, :TASK_ID2, :TASK_ID3, :TASK_ID4, :TASK_ID5)
    ORDER BY job_id, task_id;  -- show that multiple cancels worked

-- TEST7
-- verify that a task, previously not started due to lack of workers, is executed after we increase max worker count
BEGIN;
INSERT INTO ux_dist_background_job (job_type, description) VALUES ('TEST_JOB', 'SIMPLE TEST TO VERIFY MAX PARALLEL BACKGROUND EXECUTION') RETURNING job_id AS job_id1 \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID1, $job$ SELECT ux_sleep(5); $job$) RETURNING task_id AS task_id1 \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID1, $job$ SELECT ux_sleep(5); $job$) RETURNING task_id AS task_id2 \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID1, $job$ SELECT ux_sleep(5); $job$) RETURNING task_id AS task_id3 \gset
INSERT INTO ux_dist_background_job (job_type, description) VALUES ('TEST_JOB', 'SIMPLE TEST TO VERIFY MAX PARALLEL BACKGROUND EXECUTION') RETURNING job_id AS job_id2 \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID2, $job$ SELECT ux_sleep(5); $job$) RETURNING task_id AS task_id4 \gset
INSERT INTO ux_dist_background_job (job_type, description) VALUES ('TEST_JOB', 'SIMPLE TEST TO VERIFY MAX PARALLEL BACKGROUND EXECUTION') RETURNING job_id AS job_id3 \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID3, $job$ SELECT ux_sleep(5); $job$) RETURNING task_id AS task_id5 \gset
COMMIT;

SELECT uxmpp_task_wait(:TASK_ID1, desired_status => 'RUNNING');
SELECT uxmpp_task_wait(:TASK_ID2, desired_status => 'RUNNING');
SELECT uxmpp_task_wait(:TASK_ID3, desired_status => 'RUNNING');
SELECT uxmpp_task_wait(:TASK_ID4, desired_status => 'RUNNING');
SELECT uxmpp_task_wait(:TASK_ID5, desired_status => 'RUNNABLE');

SELECT task_id, status FROM ux_dist_background_task
    WHERE task_id IN (:TASK_ID1, :TASK_ID2, :TASK_ID3, :TASK_ID4, :TASK_ID5)
    ORDER BY task_id; -- show that last task is not running but ready to run(runnable)

ALTER SYSTEM SET uxmpp.max_background_task_executors TO 5;
SELECT ux_reload_conf(); -- the last runnable task will be running after change
SELECT uxmpp_job_wait(:JOB_ID3, desired_status => 'RUNNING');
SELECT task_id, status FROM ux_dist_background_task
    WHERE task_id IN (:TASK_ID1, :TASK_ID2, :TASK_ID3, :TASK_ID4, :TASK_ID5)
    ORDER BY task_id;  -- show that last task is running

SELECT uxmpp_job_cancel(:JOB_ID1);
SELECT uxmpp_job_cancel(:JOB_ID2);
SELECT uxmpp_job_cancel(:JOB_ID3);
SELECT uxmpp_job_wait(:JOB_ID1);
SELECT uxmpp_job_wait(:JOB_ID2);
SELECT uxmpp_job_wait(:JOB_ID3);

SELECT task_id, status FROM ux_dist_background_task
    WHERE task_id IN (:TASK_ID1, :TASK_ID2, :TASK_ID3, :TASK_ID4, :TASK_ID5)
    ORDER BY task_id; -- show that all tasks are cancelled

-- TEST8
-- verify that upon termination signal, all tasks fail and retry policy sets their status back to runnable
BEGIN;
INSERT INTO ux_dist_background_job (job_type, description) VALUES ('TEST_JOB', 'SIMPLE TEST TO VERIFY TERMINATION ON MONITOR') RETURNING job_id AS job_id1 \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID1, $job$ SELECT ux_sleep(5); $job$) RETURNING task_id AS task_id1 \gset
INSERT INTO ux_dist_background_job (job_type, description) VALUES ('TEST_JOB', 'SIMPLE TEST TO VERIFY TERMINATION ON MONITOR') RETURNING job_id AS job_id2 \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID2, $job$ SELECT ux_sleep(5); $job$) RETURNING task_id AS task_id2 \gset
COMMIT;

SELECT uxmpp_job_wait(:JOB_ID1, desired_status => 'RUNNING');
SELECT uxmpp_job_wait(:JOB_ID2, desired_status => 'RUNNING');

SELECT task_id, status FROM ux_dist_background_task
    WHERE task_id IN (:TASK_ID1, :TASK_ID2)
    ORDER BY task_id;


SELECT pid AS MONITOR_PID FROM ux_stat_activity WHERE application_name ~ 'task queue monitor' \gset
SELECT ux_terminate_backend(:MONITOR_PID); -- terminate monitor process

CALL uxmpp_wait_task_until_retried(:TASK_ID1); -- shows that we increased retry count for task after failure
CALL uxmpp_wait_task_until_retried(:TASK_ID2); -- shows that we increased retry count for task after failure

SELECT task_id, status, retry_count, message FROM ux_dist_background_task
    WHERE task_id IN (:TASK_ID1, :TASK_ID2)
    ORDER BY task_id; -- show that all tasks are runnable by retry policy after termination signal

SELECT uxmpp_job_cancel(:JOB_ID1);
SELECT uxmpp_job_cancel(:JOB_ID2);
SELECT uxmpp_job_wait(:JOB_ID1);
SELECT uxmpp_job_wait(:JOB_ID2);

SELECT task_id, status FROM ux_dist_background_task
    WHERE task_id IN (:TASK_ID1, :TASK_ID2)
    ORDER BY task_id; -- show that all tasks are cancelled

-- TEST9
-- verify that upon cancellation signal, all tasks are cancelled
BEGIN;
INSERT INTO ux_dist_background_job (job_type, description) VALUES ('TEST_JOB', 'SIMPLE TEST TO VERIFY CANCELLATION ON MONITOR') RETURNING job_id AS job_id1 \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID1, $job$ SELECT ux_sleep(5); $job$) RETURNING task_id AS task_id1 \gset
INSERT INTO ux_dist_background_job (job_type, description) VALUES ('TEST_JOB', 'SIMPLE TEST TO VERIFY CANCELLATION ON MONITOR') RETURNING job_id AS job_id2 \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID2, $job$ SELECT ux_sleep(5); $job$) RETURNING task_id AS task_id2 \gset
COMMIT;

SELECT uxmpp_job_wait(:JOB_ID1, desired_status => 'RUNNING');
SELECT uxmpp_job_wait(:JOB_ID2, desired_status => 'RUNNING');

SELECT task_id, status FROM ux_dist_background_task
    WHERE task_id IN (:TASK_ID1, :TASK_ID2)
    ORDER BY task_id;


SELECT pid AS MONITOR_PID FROM ux_stat_activity WHERE application_name ~ 'task queue monitor' \gset
SELECT ux_cancel_backend(:MONITOR_PID); -- cancel monitor process

SELECT uxmpp_task_wait(:TASK_ID1, desired_status => 'CANCELLED'); -- shows that we cancelled the task
SELECT uxmpp_task_wait(:TASK_ID2, desired_status => 'CANCELLED'); -- shows that we cancelled the task

SELECT uxmpp_job_wait(:JOB_ID1);
SELECT uxmpp_job_wait(:JOB_ID2);

SELECT task_id, status FROM ux_dist_background_task
    WHERE task_id IN (:TASK_ID1, :TASK_ID2)
    ORDER BY task_id; -- show that all tasks are cancelled

-- TEST10
-- verify that task is not starved by currently long running task
BEGIN;
INSERT INTO ux_dist_background_job (job_type, description) VALUES ('TEST_JOB', 'SIMPLE TEST TO VERIFY TASK EXECUTION STARVATION') RETURNING job_id AS job_id1 \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID1, $job$ SELECT ux_sleep(5); $job$) RETURNING task_id AS task_id1 \gset
INSERT INTO ux_dist_background_job (job_type, description) VALUES ('TEST_JOB', 'SIMPLE TEST TO VERIFY TASK EXECUTION STARVATION') RETURNING job_id AS job_id2 \gset
INSERT INTO ux_dist_background_task (job_id, command) VALUES (:JOB_ID2, $job$ SELECT 1; $job$) RETURNING task_id AS task_id2 \gset
COMMIT;

SELECT uxmpp_job_wait(:JOB_ID1, desired_status => 'RUNNING');
SELECT uxmpp_job_wait(:JOB_ID2, desired_status => 'FINISHED');
SELECT job_id, task_id, status FROM ux_dist_background_task
    WHERE task_id IN (:TASK_ID1, :TASK_ID2)
    ORDER BY job_id, task_id;  -- show that last task is finished without starvation
SELECT uxmpp_job_cancel(:JOB_ID1);
SELECT uxmpp_job_wait(:JOB_ID1);

SELECT job_id, task_id, status FROM ux_dist_background_task
    WHERE task_id IN (:TASK_ID1, :TASK_ID2)
    ORDER BY job_id, task_id;  -- show that task is cancelled

SET client_min_messages TO WARNING;
TRUNCATE ux_dist_background_job CASCADE;
TRUNCATE ux_dist_background_task CASCADE;
TRUNCATE ux_dist_background_task_depend;
DROP SCHEMA background_task_queue_monitor CASCADE;

ALTER SYSTEM RESET uxmpp.background_task_queue_interval;
ALTER SYSTEM RESET uxmpp.max_background_task_executors;
SELECT ux_reload_conf();
