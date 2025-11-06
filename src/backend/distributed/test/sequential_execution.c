/*-------------------------------------------------------------------------
 *
 * test/src/sequential_execution.c
 *
 * This file contains functions to test setting uxmpp.multi_shard_modify_mode
 * GUC.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#include "uxdb.h"
#include "fmgr.h"

#include "distributed/multi_executor.h"


/* exports for SQL callable functions */
UX_FUNCTION_INFO_V1(set_local_multi_shard_modify_mode_to_sequential);


/*
 * set_local_multi_shard_modify_mode_to_sequential is a SQL
 * interface for testing SetLocalMultiShardModifyModeToSequential().
 */
Datum
set_local_multi_shard_modify_mode_to_sequential(UX_FUNCTION_ARGS)
{
	SetLocalMultiShardModifyModeToSequential();

	UX_RETURN_VOID();
}
