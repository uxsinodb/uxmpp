/*-------------------------------------------------------------------------
 *
 * ux_dist_shard.h
 *	  definition of the "shard" relation (ux_dist_shard).
 *
 * This table maps logical tables to their remote partitions (from this point
 * on, we use the terms remote partition and shard interchangeably). All changes
 * concerning the creation, deletion, merging, and split of remote partitions
 * reference this table.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#ifndef UX_DIST_SHARD_H
#define UX_DIST_SHARD_H

/* ----------------
 *		ux_dist_shard definition.
 * ----------------
 */
typedef struct FormData_ux_dist_shard
{
	Oid logicalrelid;         /* logical relation id; references ux_class oid */
	int64 shardid;            /* global shardId representing remote partition */
	char shardstorage;        /* shard storage type; see codes below */
#ifdef CATALOG_VARLEN           /* variable-length fields start here */
	text shardalias_DROPPED;      /* dropped column, not in use */
	text shardminvalue;        /* partition key's minimum value in shard */
	text shardmaxvalue;        /* partition key's maximum value in shard */
#endif
} FormData_ux_dist_shard;

/* ----------------
 *      Form_ux_dist_shards corresponds to a pointer to a tuple with
 *      the format of ux_dist_shards relation.
 * ----------------
 */
typedef FormData_ux_dist_shard *Form_ux_dist_shard;

/* ----------------
 *      compiler constants for ux_dist_shards
 * ----------------
 */
#define Natts_ux_dist_shard 6
#define Anum_ux_dist_shard_logicalrelid 1
#define Anum_ux_dist_shard_shardid 2
#define Anum_ux_dist_shard_shardstorage 3
#define Anum_ux_dist_shard_shardalias_DROPPED 4
#define Anum_ux_dist_shard_shardminvalue 5
#define Anum_ux_dist_shard_shardmaxvalue 6

/*
 * Valid values for shard storage types include foreign table, (standard) table
 * and columnar table.
 */
#define SHARD_STORAGE_FOREIGN 'f'
#define SHARD_STORAGE_TABLE 't'
#define SHARD_STORAGE_VIRTUAL 'v'


#endif   /* UX_DIST_SHARD_H */
