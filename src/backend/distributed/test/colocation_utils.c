/*-------------------------------------------------------------------------
 *
 * test/src/colocations_utils.c
 *
 * This file contains functions to test co-location functionality
 * within UXmpp.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#include "uxdb.h"
#include "fmgr.h"

#include "catalog/ux_type.h"
#include "distributed/colocation_utils.h"
#include "distributed/listutils.h"
#include "distributed/metadata_cache.h"
#include "distributed/utils/array_type.h"


/* declarations for dynamic loading */
UX_FUNCTION_INFO_V1(get_table_colocation_id);
UX_FUNCTION_INFO_V1(tables_colocated);
UX_FUNCTION_INFO_V1(shards_colocated);
UX_FUNCTION_INFO_V1(get_colocated_table_array);
UX_FUNCTION_INFO_V1(find_shard_interval_index);


/*
 * get_table_colocation_id returns colocation id of given distributed table.
 */
Datum
get_table_colocation_id(UX_FUNCTION_ARGS)
{
	Oid distributedTableId = UX_GETARG_OID(0);
	uint32 colocationId = TableColocationId(distributedTableId);

	UX_RETURN_INT32(colocationId);
}


/*
 * tables_colocated checks if given two tables are co-located or not. If they are
 * co-located, this function returns true.
 */
Datum
tables_colocated(UX_FUNCTION_ARGS)
{
	Oid leftDistributedTableId = UX_GETARG_OID(0);
	Oid rightDistributedTableId = UX_GETARG_OID(1);
	bool tablesColocated = TablesColocated(leftDistributedTableId,
										   rightDistributedTableId);

	UX_RETURN_BOOL(tablesColocated);
}


/*
 * shards_colocated checks if given two shards are co-located or not. If they are
 * co-located, this function returns true.
 */
Datum
shards_colocated(UX_FUNCTION_ARGS)
{
	uint32 leftShardId = UX_GETARG_UINT32(0);
	uint32 rightShardId = UX_GETARG_UINT32(1);
	ShardInterval *leftShard = LoadShardInterval(leftShardId);
	ShardInterval *rightShard = LoadShardInterval(rightShardId);

	bool shardsColocated = ShardsColocated(leftShard, rightShard);

	UX_RETURN_BOOL(shardsColocated);
}


/*
 * get_colocated_tables_array returns array of table oids which are co-located with given
 * distributed table.
 */
Datum
get_colocated_table_array(UX_FUNCTION_ARGS)
{
	Oid distributedTableId = UX_GETARG_OID(0);

	List *colocatedTableList = ColocatedTableList(distributedTableId);
	int colocatedTableCount = list_length(colocatedTableList);
	Datum *colocatedTablesDatumArray = palloc0(colocatedTableCount * sizeof(Datum));
	Oid arrayTypeId = OIDOID;
	int colocatedTableIndex = 0;

	Oid colocatedTableId = InvalidOid;
	foreach_oid(colocatedTableId, colocatedTableList)
	{
		Datum colocatedTableDatum = ObjectIdGetDatum(colocatedTableId);

		colocatedTablesDatumArray[colocatedTableIndex] = colocatedTableDatum;
		colocatedTableIndex++;
	}

	ArrayType *colocatedTablesArrayType = DatumArrayToArrayType(colocatedTablesDatumArray,
																colocatedTableCount,
																arrayTypeId);

	UX_RETURN_ARRAYTYPE_P(colocatedTablesArrayType);
}


/*
 * find_shard_interval_index finds index of given shard in sorted shard interval list.
 */
Datum
find_shard_interval_index(UX_FUNCTION_ARGS)
{
	uint32 shardId = UX_GETARG_UINT32(0);
	ShardInterval *shardInterval = LoadShardInterval(shardId);
	uint32 shardIndex = ShardIndex(shardInterval);

	UX_RETURN_INT32(shardIndex);
}
