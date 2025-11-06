/*-------------------------------------------------------------------------
 *
 * uxmpp_dist_stat_activity.c
 *
 *	The methods in the file are deprecated.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#include "uxdb.h"
#include "miscadmin.h"
#include "funcapi.h"

UX_FUNCTION_INFO_V1(uxmpp_dist_stat_activity);
UX_FUNCTION_INFO_V1(uxmpp_worker_stat_activity);

/* This UDF is deprecated. */
Datum
uxmpp_dist_stat_activity(UX_FUNCTION_ARGS)
{
	ereport(ERROR, (errmsg("This UDF is deprecated.")));

	UX_RETURN_NULL();
}


/* This UDF is deprecated. */
Datum
uxmpp_worker_stat_activity(UX_FUNCTION_ARGS)
{
	ereport(ERROR, (errmsg("This UDF is deprecated.")));

	UX_RETURN_NULL();
}
