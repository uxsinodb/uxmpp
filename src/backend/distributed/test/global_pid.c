/*-------------------------------------------------------------------------
 *
 * test/src/global_pid.c
 *
 * This file contains functions to test the global pid.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#include "uxdb.h"
#include "fmgr.h"

#include "distributed/backend_data.h"
#include "distributed/metadata_cache.h"

UX_FUNCTION_INFO_V1(test_assign_global_pid);


/*
 * test_assign_global_pid is the wrapper UDF for AssignGlobalPID and is only meant for use
 * in tests.
 */
Datum
test_assign_global_pid(UX_FUNCTION_ARGS)
{
	CheckUXmppVersion(ERROR);

	AssignGlobalPID(application_name);

	UX_RETURN_VOID();
}
