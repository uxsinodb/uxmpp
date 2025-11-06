/*-------------------------------------------------------------------------
 *
 * uxmpp_global_signal.c
 *    Commands for UXmpp' overriden versions of ux_cancel_backend
 *    and ux_terminate_backend statements.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#include "uxdb.h"

#include "distributed/ux_version_constants.h"

#include "distributed/backend_data.h"
#include "distributed/metadata_cache.h"
#include "distributed/remote_commands.h"
#include "distributed/worker_manager.h"
#include "lib/stringinfo.h"
#include "signal.h"

static bool UXmppSignalBackend(uint64 globalPID, uint64 timeout, int sig);

UX_FUNCTION_INFO_V1(uxmpp_cancel_backend);
UX_FUNCTION_INFO_V1(uxmpp_terminate_backend);

/*
 * ux_cancel_backend overrides the Uxdb' ux_cancel_backend to cancel
 * a query with a global pid so a query can be cancelled from another node.
 *
 * To cancel a query that is on another node, a ux_cancel_backend command is sent
 * to that node. This new command is sent with pid instead of global pid, so original
 * ux_cancel_backend function is used.
 */
Datum
uxmpp_cancel_backend(UX_FUNCTION_ARGS)
{
	CheckUXmppVersion(ERROR);

	uint64 pid = UX_GETARG_INT64(0);

	int sig = SIGINT;
	uint64 timeout = 0;
	bool success = UXmppSignalBackend(pid, timeout, sig);

	UX_RETURN_BOOL(success);
}


/*
 * ux_terminate_backend overrides the Uxdb' ux_terminate_backend to terminate
 * a query with a global pid so a query can be terminated from another node.
 *
 * To terminate a query that is on another node, a ux_terminate_backend command is sent
 * to that node. This new command is sent with pid instead of global pid, so original
 * ux_terminate_backend function is used.
 */
Datum
uxmpp_terminate_backend(UX_FUNCTION_ARGS)
{
	CheckUXmppVersion(ERROR);

	uint64 pid = UX_GETARG_INT64(0);
	uint64 timeout = UX_GETARG_INT64(1);

	int sig = SIGTERM;
	bool success = UXmppSignalBackend(pid, timeout, sig);

	UX_RETURN_BOOL(success);
}


/*
 * UXmppSignalBackend gets a global pid and and ends the original query with the global pid
 * that might have started in another node by connecting to that node and running either
 * ux_cancel_backend or ux_terminate_backend based on the withTerminate argument.
 */
static bool
UXmppSignalBackend(uint64 globalPID, uint64 timeout, int sig)
{
	Assert((sig == SIGINT) || (sig == SIGTERM));

#if UX_VERSION_NUM < UX_VERSION_14
	if (timeout != 0)
	{
		elog(ERROR, "timeout parameter is only supported on Uxdb 14 or later");
	}
#endif

	bool missingOk = false;
	int nodeId = ExtractNodeIdFromGlobalPID(globalPID, missingOk);
	int processId = ExtractProcessIdFromGlobalPID(globalPID);

	WorkerNode *workerNode = FindNodeWithNodeId(nodeId, missingOk);

	StringInfo cancelQuery = makeStringInfo();

	if (sig == SIGINT)
	{
		appendStringInfo(cancelQuery, "SELECT ux_cancel_backend(%d::integer)", processId);
	}
	else
	{
#if UX_VERSION_NUM >= UX_VERSION_14
		appendStringInfo(cancelQuery,
						 "SELECT ux_terminate_backend(%d::integer, %lu::bigint)",
						 processId, timeout);
#else
		appendStringInfo(cancelQuery, "SELECT ux_terminate_backend(%d::integer)",
						 processId);
#endif
	}

	int connectionFlags = 0;
	MultiConnection *connection = GetNodeConnection(connectionFlags,
													workerNode->workerName,
													workerNode->workerPort);

	if (!SendRemoteCommand(connection, cancelQuery->data))
	{
		/* if we cannot connect, we warn and report false */
		ReportConnectionError(connection, WARNING);
		return false;
	}

	bool raiseInterrupts = true;
	UXresult *queryResult = GetRemoteCommandResult(connection, raiseInterrupts);

	/* if remote node throws an error, we also throw an error */
	if (!IsResponseOK(queryResult))
	{
		ReportResultError(connection, queryResult, ERROR);
	}

	StringInfo queryResultString = makeStringInfo();
	bool success = EvaluateSingleQueryResult(connection, queryResult, queryResultString);
	if (success && strcmp(queryResultString->data, "f") == 0)
	{
		/* worker node returned "f" */
		success = false;
	}

	UXSQLclear(queryResult);

	bool raiseErrors = false;
	ClearResults(connection, raiseErrors);

	return success;
}
