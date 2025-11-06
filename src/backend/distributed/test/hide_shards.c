/*-------------------------------------------------------------------------
 *
 * hide_shards.c
 *
 * This file contains functions to provide helper UDFs for hiding
 * shards from the applications.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */
#include "uxdb.h"
#include "funcapi.h"
#include "miscadmin.h"
#include "uxstat.h"

#include "distributed/metadata_utility.h"
#include "distributed/worker_shard_visibility.h"


UX_FUNCTION_INFO_V1(set_backend_type);

/*
 * set_backend_type is an external API to set the MyBackendType and
 * re-checks the shard visibility.
 */
Datum
set_backend_type(UX_FUNCTION_ARGS)
{
	EnsureSuperUser();

	MyBackendType = UX_GETARG_INT32(0);

	elog(NOTICE, "backend type switched to: %s",
		 GetBackendTypeDesc(MyBackendType));

	ResetHideShardsDecision();

	UX_RETURN_VOID();
}
