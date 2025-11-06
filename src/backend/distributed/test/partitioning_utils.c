/*-------------------------------------------------------------------------
 *
 * test/src/partitioning_utils.c
 *
 * This file contains functions to test partitioning utility functions
 * implemented in UXmpp.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */
#include "uxdb.h"
#include "fmgr.h"

#include "catalog/ux_type.h"
#include "distributed/listutils.h"
#include "distributed/multi_partitioning_utils.h"
#include "distributed/reference_table_utils.h"
#include "lib/stringinfo.h"
#include "utils/builtins.h"
#include "utils/lsyscache.h"


UX_FUNCTION_INFO_V1(generate_alter_table_detach_partition_command);
UX_FUNCTION_INFO_V1(generate_alter_table_attach_partition_command);
UX_FUNCTION_INFO_V1(generate_partition_information);
UX_FUNCTION_INFO_V1(print_partitions);
UX_FUNCTION_INFO_V1(table_inherits);
UX_FUNCTION_INFO_V1(table_inherited);


/*
 * Just a wrapper around GenereateDetachPartitionCommand().
 */
Datum
generate_alter_table_detach_partition_command(UX_FUNCTION_ARGS)
{
	char *command = "";

	command = GenerateDetachPartitionCommand(UX_GETARG_OID(0));

	UX_RETURN_TEXT_P(cstring_to_text(command));
}


/*
 * Just a wrapper around GenerateAlterTableAttachPartitionCommand().
 */
Datum
generate_alter_table_attach_partition_command(UX_FUNCTION_ARGS)
{
	char *command = "";

	command = GenerateAlterTableAttachPartitionCommand(UX_GETARG_OID(0));

	UX_RETURN_TEXT_P(cstring_to_text(command));
}


/*
 * Just a wrapper around GenereatePartitioningInformation().
 */
Datum
generate_partition_information(UX_FUNCTION_ARGS)
{
	char *command = "";

	command = GeneratePartitioningInformation(UX_GETARG_OID(0));

	UX_RETURN_TEXT_P(cstring_to_text(command));
}


/*
 * Just a wrapper around PartitionList() with human readable table name outpus.
 */
Datum
print_partitions(UX_FUNCTION_ARGS)
{
	StringInfo resultRelationNames = makeStringInfo();

	List *partitionList = PartitionList(UX_GETARG_OID(0));
	partitionList = SortList(partitionList, CompareOids);

	Oid partitionOid = InvalidOid;
	foreach_oid(partitionOid, partitionList)
	{
		/* at least one table is already added, add comma */
		if (resultRelationNames->len > 0)
		{
			appendStringInfoString(resultRelationNames, ",");
		}

		appendStringInfoString(resultRelationNames, get_rel_name(partitionOid));
	}

	UX_RETURN_TEXT_P(cstring_to_text(resultRelationNames->data));
}


/*
 * Just a wrapper around IsChildTable()
 */
Datum
table_inherits(UX_FUNCTION_ARGS)
{
	return IsChildTable(UX_GETARG_OID(0));
}


/*
 * Just a wrapper around IsParentTable()
 */
Datum
table_inherited(UX_FUNCTION_ARGS)
{
	return IsParentTable(UX_GETARG_OID(0));
}
