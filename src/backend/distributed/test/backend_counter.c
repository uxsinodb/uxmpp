/*-------------------------------------------------------------------------
 *
 * test/src/backend_counter.c
 *
 * This file contains functions to test the active backend counter
 * within UXmpp.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#include "uxdb.h"
#include "fmgr.h"

#include "distributed/backend_data.h"


/* declarations for dynamic loading */
UX_FUNCTION_INFO_V1(get_all_active_client_backend_count);


/*
 * get_all_active_client_backend_count returns the active
 * client backend count.
 */
Datum
get_all_active_client_backend_count(UX_FUNCTION_ARGS)
{
	UX_RETURN_UINT32(GetExternalClientBackendCount());
}
