/*-------------------------------------------------------------------------
 *
 * ux_send_cancellation.c
 *
 * This file contains functions to test setting ux_send_cancellation.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#include "uxdb.h"
#include "miscadmin.h"
#include "fmgr.h"
#include "port.h"

#include "uxmaster/uxmaster.h"


#define UX_SEND_CANCELLATION_VERSION \
	"ux_send_cancellation (UXsinoDB) " UX_VERSION "\n"


/* exports for SQL callable functions */
UX_FUNCTION_INFO_V1(get_cancellation_key);
UX_FUNCTION_INFO_V1(run_ux_send_cancellation);


/*
 * get_cancellation_key returns the cancellation key of the current process
 * as an integer.
 */
Datum
get_cancellation_key(UX_FUNCTION_ARGS)
{
	UX_RETURN_INT32(MyCancelKey);
}


/*
 * run_ux_send_cancellation runs the ux_send_cancellation program with
 * the specified arguments
 */
Datum
run_ux_send_cancellation(UX_FUNCTION_ARGS)
{
	int pid = UX_GETARG_INT32(0);
	int cancelKey = UX_GETARG_INT32(1);

	char sendCancellationPath[MAXUXPATH];
	char command[1024];

	/* Locate executable backend before we change working directory */
	if (find_other_exec(my_exec_path, "ux_send_cancellation",
						UX_SEND_CANCELLATION_VERSION,
						sendCancellationPath) < 0)
	{
		ereport(ERROR, (errmsg("could not locate ux_send_cancellation")));
	}

	ux_snprintf(command, sizeof(command), "%s %d %d %s %d",
				sendCancellationPath, pid, cancelKey, "localhost", PostPortNumber);

	if (system(command) != 0)
	{
		ereport(ERROR, (errmsg("failed to run command: %s", command)));
	}

	UX_RETURN_VOID();
}
