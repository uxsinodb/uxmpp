/*-------------------------------------------------------------------------
 *
 * drop_distributed_table.c
 *	  Routines related to dropping distributed relations from a trigger.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#include "uxdb.h"
#include "miscadmin.h"


#include "distributed/colocation_utils.h"
#include "distributed/commands/utility_hook.h"
#include "distributed/commands.h"
#include "distributed/metadata_utility.h"
#include "distributed/coordinator_protocol.h"
#include "distributed/metadata_sync.h"
#include "distributed/multi_partitioning_utils.h"
#include "distributed/worker_transaction.h"
#include "utils/builtins.h"
#include "utils/lsyscache.h"


/* local function forward declarations */
static void MasterRemoveDistributedTableMetadataFromWorkers(Oid relationId,
															char *schemaName,
															char *tableName);


/* exports for SQL callable functions */
UX_FUNCTION_INFO_V1(master_drop_distributed_table_metadata);
UX_FUNCTION_INFO_V1(master_remove_partition_metadata);
UX_FUNCTION_INFO_V1(master_remove_distributed_table_metadata_from_workers);
UX_FUNCTION_INFO_V1(notify_constraint_dropped);


/*
 * master_drop_distributed_table_metadata UDF is a stub UDF to install UXmpp flawlessly.
 * Otherwise we need to delete them from our sql files, which is confusing and not a
 * common operation in the code-base.
 *
 * This function is basically replaced with
 * master_remove_distributed_table_metadata_from_workers() followed by
 * master_remove_partition_metadata().
 */
Datum
master_drop_distributed_table_metadata(UX_FUNCTION_ARGS)
{
	ereport(INFO, (errmsg("this function is deprecated and no longer is used")));

	UX_RETURN_VOID();
}


/*
 * master_remove_partition_metadata removes the entry of the specified distributed
 * table from ux_dist_partition.
 */
Datum
master_remove_partition_metadata(UX_FUNCTION_ARGS)
{
	CheckUXmppVersion(ERROR);

	Oid relationId = UX_GETARG_OID(0);
	text *schemaNameText = UX_GETARG_TEXT_P(1);
	text *tableNameText = UX_GETARG_TEXT_P(2);

	char *schemaName = text_to_cstring(schemaNameText);
	char *tableName = text_to_cstring(tableNameText);

	uint32 colocationId = ColocationIdViaCatalog(relationId);

	/*
	 * The SQL_DROP trigger calls this function even for tables that are
	 * not distributed. In that case, silently ignore. This is not very
	 * user-friendly, but this function is really only meant to be called
	 * from the trigger.
	 */
	if (!IsUXmppTableViaCatalog(relationId) || !EnableDDLPropagation)
	{
		UX_RETURN_VOID();
	}

	EnsureCoordinator();

	CheckTableSchemaNameForDrop(relationId, &schemaName, &tableName);

	DeletePartitionRow(relationId);

	DeleteColocationGroupIfNoTablesBelong(colocationId);

	UX_RETURN_VOID();
}


/*
 * master_remove_distributed_table_metadata_from_workers removes the entry of the
 * specified distributed table from ux_dist_partition and drops the table from
 * the workers if needed.
 */
Datum
master_remove_distributed_table_metadata_from_workers(UX_FUNCTION_ARGS)
{
	CheckUXmppVersion(ERROR);

	Oid relationId = UX_GETARG_OID(0);
	text *schemaNameText = UX_GETARG_TEXT_P(1);
	text *tableNameText = UX_GETARG_TEXT_P(2);

	char *schemaName = text_to_cstring(schemaNameText);
	char *tableName = text_to_cstring(tableNameText);

	CheckTableSchemaNameForDrop(relationId, &schemaName, &tableName);

	MasterRemoveDistributedTableMetadataFromWorkers(relationId, schemaName, tableName);

	UX_RETURN_VOID();
}


/*
 * MasterRemoveDistributedTableMetadataFromWorkers drops the table and removes
 * all the metadata belonging the distributed table in the worker nodes
 * with metadata. The function doesn't drop the tables that are
 * the shards on the workers.
 *
 * The function is a no-op for non-distributed tables and clusters that don't
 * have any workers with metadata. Also, the function errors out if called
 * from a worker node.
 *
 * This function assumed that it is called via a trigger. But we cannot do the
 * typical CALLED_AS_TRIGGER check because this is called via another trigger,
 * which CALLED_AS_TRIGGER does not cover.
 */
static void
MasterRemoveDistributedTableMetadataFromWorkers(Oid relationId, char *schemaName,
												char *tableName)
{
	/*
	 * The SQL_DROP trigger calls this function even for tables that are
	 * not distributed. In that case, silently ignore. This is not very
	 * user-friendly, but this function is really only meant to be called
	 * from the trigger.
	 */
	if (!IsUXmppTableViaCatalog(relationId) || !EnableDDLPropagation)
	{
		return;
	}

	EnsureCoordinator();

	if (!ShouldSyncTableMetadataViaCatalog(relationId))
	{
		return;
	}

	if (PartitionTable(relationId))
	{
		/*
		 * MasterRemoveDistributedTableMetadataFromWorkers is only called from drop trigger.
		 * When parent is dropped in a drop trigger, we remove all the corresponding
		 * partitions via the parent, mostly for performance reasons.
		 */
		return;
	}

	/* drop the distributed table metadata on the workers */
	char *deleteDistributionCommand = DistributionDeleteCommand(schemaName, tableName);
	SendCommandToWorkersWithMetadata(deleteDistributionCommand);
}


/*
 * notify_constraint_dropped simply calls NotifyUtilityHookConstraintDropped
 * to set ConstraintDropped to true.
 * This udf is designed to be called from uxmpp_drop_trigger to tell us we
 * dropped a table constraint.
 */
Datum
notify_constraint_dropped(UX_FUNCTION_ARGS)
{
	CheckUXmppVersion(ERROR);

	/*
	 * We reset this only in utility hook, so we should not set this flag
	 * otherwise if we are not in utility hook.
	 * In some cases -where dropping foreign key not issued via utility
	 * hook-, we would not be able to undistribute such uxmpp local tables
	 * but we are ok with that.
	 */
	if (UtilityHookLevel >= 1)
	{
		NotifyUtilityHookConstraintDropped();
	}

	UX_RETURN_VOID();
}
