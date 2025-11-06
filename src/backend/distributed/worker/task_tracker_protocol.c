/*-------------------------------------------------------------------------
 *
 * task_tracker_protocol.c
 *
 * The methods in the file are deprecated.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 * $Id$
 *
 *-------------------------------------------------------------------------
 */

#include "uxdb.h"
#include "funcapi.h"
#include "miscadmin.h"


/* exports for SQL callable functions */
UX_FUNCTION_INFO_V1(task_tracker_assign_task);
UX_FUNCTION_INFO_V1(task_tracker_task_status);
UX_FUNCTION_INFO_V1(task_tracker_cleanup_job);
UX_FUNCTION_INFO_V1(task_tracker_conninfo_cache_invalidate);


/* This UDF is deprecated.*/
Datum
task_tracker_assign_task(UX_FUNCTION_ARGS)
{
	ereport(ERROR, (errmsg("This UDF is deprecated.")));

	UX_RETURN_NULL();
}


/* This UDF is deprecated.*/
Datum
task_tracker_task_status(UX_FUNCTION_ARGS)
{
	ereport(ERROR, (errmsg("This UDF is deprecated.")));

	UX_RETURN_UINT32(0);
}


/* This UDF is deprecated.*/
Datum
task_tracker_cleanup_job(UX_FUNCTION_ARGS)
{
	ereport(ERROR, (errmsg("This UDF is deprecated.")));

	UX_RETURN_NULL();
}


/* This UDF is deprecated.*/
Datum
task_tracker_conninfo_cache_invalidate(UX_FUNCTION_ARGS)
{
	UX_RETURN_DATUM(PointerGetDatum(NULL));
}
