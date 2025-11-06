/*-------------------------------------------------------------------------
 *
 * shard_utils.h
 *   Utilities related to shards.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#ifndef SHARD_UTILS_H
#define SHARD_UTILS_H

#include "uxdb.h"

extern Oid GetTableLocalShardOid(Oid uxmppTableOid, uint64 shardId);
extern char * GetLongestShardName(Oid uxmppTableOid, char *finalRelationName);
extern char * GetLongestShardNameForLocalPartition(Oid parentTableOid,
												   char *partitionRelationName);

#endif /* SHARD_UTILS_H */
