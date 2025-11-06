/*-------------------------------------------------------------------------
 *
 * background_jobs.h
 *	  Functions related to running the background tasks queue monitor.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#ifndef UXMPP_BACKGROUND_JOBS_H
#define UXMPP_BACKGROUND_JOBS_H

#include "uxdb.h"

#include "uxmaster/bgworker.h"

#include "distributed/metadata_utility.h"


/*
 * BackgroundExecutorHashEntry hash table entry to refer existing task executors
 */
typedef struct BackgroundExecutorHashEntry
{
	/* hash key must be the first to hash correctly */
	int64 taskid;

	BackgroundWorkerHandle *handle;
	dsm_segment *seg;
	int64 jobid;
	StringInfo message;
} BackgroundExecutorHashEntry;


/*
 * TaskExecutionStatus status for task execution in queue monitor
 */
typedef enum TaskExecutionStatus
{
	TASK_EXECUTION_STATUS_SUCCESS = 0,
	TASK_EXECUTION_STATUS_ERROR,
	TASK_EXECUTION_STATUS_CANCELLED,
	TASK_EXECUTION_STATUS_RUNNING,
	TASK_EXECUTION_STATUS_WOULDBLOCK
} TaskExecutionStatus;


/*
 * QueueMonitorExecutionContext encapsulates info related to executors and tasks
 * in queue monitor
 */
typedef struct QueueMonitorExecutionContext
{
	/* current total # of parallel task executors */
	int64 currentExecutorCount;

	/* map of current executors */
	HTAB *currentExecutors;

	/* last background allocation failure timestamp */
	TimestampTz backgroundWorkerFailedStartTime;

	/* useful to track if all tasks EWOULDBLOCK'd at current iteration */
	bool allTasksWouldBlock;

	/* context for monitor related allocations */
	MemoryContext ctx;
} QueueMonitorExecutionContext;


/*
 * TaskExecutionContext encapsulates info for currently executed task in queue monitor
 */
typedef struct TaskExecutionContext
{
	/* active background executor entry */
	BackgroundExecutorHashEntry *handleEntry;

	/* active background task */
	BackgroundTask *task;

	/* context for queue monitor */
	QueueMonitorExecutionContext *queueMonitorExecutionContext;
} TaskExecutionContext;


extern BackgroundWorkerHandle * StartUXmppBackgroundTaskQueueMonitor(Oid database,
																	 Oid extensionOwner);
extern void UXmppBackgroundTaskQueueMonitorMain(Datum arg);
extern void UXmppBackgroundTaskExecutor(Datum main_arg);

extern Datum uxmpp_job_cancel(UX_FUNCTION_ARGS);
extern Datum uxmpp_job_wait(UX_FUNCTION_ARGS);
extern Datum uxmpp_task_wait(UX_FUNCTION_ARGS);
extern void uxmpp_job_wait_internal(int64 jobid, BackgroundJobStatus *desiredStatus);
extern void uxmpp_task_wait_internal(int64 taskid, BackgroundTaskStatus *desiredStatus);

#endif /*UXMPP_BACKGROUND_JOBS_H */
