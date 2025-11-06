/*-------------------------------------------------------------------------
 *
 * worker_split_shard_release_dsm.c
 *    This file contains functions to release dynamic shared memory segment
 *    allocated during split workflow.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */
#include "uxdb.h"
#include "distributed/shardinterval_utils.h"
#include "distributed/shardsplit_shared_memory.h"


/* declarations for dynamic loading */
UX_FUNCTION_INFO_V1(worker_split_shard_release_dsm);

Datum
worker_split_shard_release_dsm(UX_FUNCTION_ARGS)
{
	ReleaseSharedMemoryOfShardSplitInfo();
	UX_RETURN_VOID();
}
