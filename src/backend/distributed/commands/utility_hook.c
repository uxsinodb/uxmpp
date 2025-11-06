/*-------------------------------------------------------------------------
 * utility_hook.c
 *	  UXmpp utility hook and related functionality.
 *
 * The utility hook is called by UXsinoDB when processing any command
 * that is not SELECT, UPDATE, DELETE, INSERT, in place of the regular
 * PostprocessUtility function. We use this primarily to implement (or in
 * some cases prevent) DDL commands and COPY on distributed tables.
 *
 * For DDL commands that affect distributed tables, we check whether
 * they are valid (and implemented) for the distributed table and then
 * propagate the command to all shards and, in case of MX, to distributed
 * tables on other nodes. We still call the original ProcessUtility
 * function to apply catalog changes on the coordinator.
 *
 * For COPY into a distributed table, we provide an alternative
 * implementation in ProcessCopyStmt that sends rows to shards based
 * on their distribution column value instead of writing it to the local
 * table on the coordinator. For COPY from a distributed table, we
 * replace the table with a SELECT * FROM table and pass it back to
 * PostprocessUtility, which will plan the query via the distributed planner
 * hook.
 *
 * Copyright (c) UXmpp Data, Inc.
 *-------------------------------------------------------------------------
 */

#include "distributed/ux_version_constants.h"

#include "uxdb.h"
#include "miscadmin.h"

#include "access/attnum.h"
#include "access/genam.h"
#include "access/heapam.h"
#include "access/htup_details.h"
#if UX_VERSION_NUM < 140000
#include "access/xact.h"
#endif
#include "catalog/catalog.h"
#include "catalog/ux_depend.h"
#include "catalog/dependency.h"
#include "catalog/ux_type.h"
#include "uxmpp_version.h"
#include "commands/dbcommands.h"
#include "commands/defrem.h"
#include "commands/extension.h"
#include "commands/tablecmds.h"
#include "distributed/adaptive_executor.h"
#include "distributed/backend_data.h"
#include "distributed/uxmpp_depended_object.h"
#include "distributed/colocation_utils.h"
#include "distributed/commands.h"
#include "distributed/commands/multi_copy.h"
#include "distributed/commands/utility_hook.h" /* IWYU pragma: keep */
#include "distributed/coordinator_protocol.h"
#include "distributed/deparser.h"
#include "distributed/deparse_shard_query.h"
#include "distributed/foreign_key_relationship.h"
#include "distributed/listutils.h"
#include "distributed/local_executor.h"
#include "distributed/maintenanced.h"
#include "distributed/coordinator_protocol.h"
#include "distributed/multi_logical_replication.h"
#include "distributed/multi_partitioning_utils.h"
#if UX_VERSION_NUM < 140000
#include "distributed/metadata_cache.h"
#endif
#include "distributed/metadata_sync.h"
#include "distributed/multi_executor.h"
#include "distributed/multi_explain.h"
#include "distributed/multi_physical_planner.h"
#include "distributed/reference_table_utils.h"
#include "distributed/resource_lock.h"
#include "distributed/string_utils.h"
#include "distributed/transaction_management.h"
#include "distributed/version_compat.h"
#include "distributed/worker_shard_visibility.h"
#include "distributed/worker_transaction.h"
#include "foreign/foreign.h"
#include "lib/stringinfo.h"
#include "nodes/parsenodes.h"
#include "nodes/ux_list.h"
#include "nodes/makefuncs.h"
#include "parser/parse_type.h"
#include "tcop/utility.h"
#include "utils/builtins.h"
#include "utils/fmgroids.h"
#include "utils/lsyscache.h"
/*
 * ----BELOW----
 * Added by Jiao Lanlan for #65125 "any changes in data defination and check 
 * constraints is not allowed if both local table and distributed table exist
 * in the inheritance hierarchy" on 12/24,2019
 */
//#include "utils/ruleutils.h"
/*
 * Added by Jiao Lanlan for #65125 "any changes in data defination and check 
 * constraints is not allowed if both local table and distributed table exist
 * in the inheritance hierarchy" on 12/24,2019
 * ----ABOVE----
 */
#include "utils/snapmgr.h"
#include "utils/syscache.h"


bool EnableDDLPropagation = true; /* ddl propagation is enabled */
int CreateObjectPropagationMode = CREATE_OBJECT_PROPAGATION_IMMEDIATE;
PropSetCmdBehavior PropagateSetCommands = PROPSETCMD_NONE; /* SET prop off */
static bool shouldInvalidateForeignKeyGraph = false;
static int activeAlterTables = 0;
static int activeDropSchemaOrDBs = 0;
static bool ConstraintDropped = false;

ProcessUtility_hook_type PrevProcessUtility = NULL;
int UtilityHookLevel = 0;


/* Local functions forward declarations for helper functions */
static void ProcessUtilityInternal(PlannedStmt *pstmt,
								   const char *queryString,
								   ProcessUtilityContext context,
								   ParamListInfo params,
								   struct QueryEnvironment *queryEnv,
								   DestReceiver *dest,
								   QueryCompletion *completionTag);
#if UX_VERSION_NUM >= 140000
static void set_indexsafe_procflags(void);
#endif
static char * CurrentSearchPath(void);
static void IncrementUtilityHookCountersIfNecessary(Node *parsetree);
static void PostStandardProcessUtility(Node *parsetree);
static void DecrementUtilityHookCountersIfNecessary(Node *parsetree);
static bool IsDropSchemaOrDB(Node *parsetree);
static bool ShouldCheckUndistributeUXmppLocalTables(void);


/*
 * ProcessUtilityParseTree is a convenience method to create a PlannedStmt out of
 * pieces of a utility statement before invoking ProcessUtility.
 */
void
ProcessUtilityParseTree(Node *node, const char *queryString, ProcessUtilityContext
						context,
						ParamListInfo params, DestReceiver *dest,
						QueryCompletion *completionTag)
{
	PlannedStmt *plannedStmt = makeNode(PlannedStmt);
	plannedStmt->commandType = CMD_UTILITY;
	plannedStmt->utilityStmt = node;

	ProcessUtility_compat(plannedStmt, queryString, false, context, params, NULL, dest,
						  completionTag);
}

/*
 * ----BELOW----
 * Added by Jiao Lanlan for #65125 "any changes in data defination and check 
 * constraints is not allowed if both local table and distributed table exist
 * in the inheritance hierarchy" on 12/24,2019
 */
/*
 * @brief
 * IsAlterTableCommandUnSupported decides whether a alter table statement is not
 * allowed. This function examines whether there are both local table 
 * and distributed table in the inheritance hierarchy, and whether at least one of
 * the following statements exist:
 *
 * 1. alter table ... add constraint ... check ...
 * 2. alter table ... drop constraint xxx (xxx is a check constraint)
 * 3. alter table ... add/drop column ...
 * 4. alter table ... alter column ... type ...
 * 5. alter table ... alter column ... set/drop not null
 * 6. alter table ... alter column ... set/drop default.
 * 
 * If both of the examine result turn out true, then the alter statement is not supported. 
 *
 * @param[in] alterTableStatement		alter statement
 * @return
 *		true means that the alter table statement is not supported
 */
/*
static bool
IsAlterTableCommandUnSupported(AlterTableStmt *alterTableStatement)
{
	LOCKMODE lockmode = NoLock;
	Oid leftRelationId = InvalidOid;
	char leftRelationKind;
	List *commandList = NIL;
	ListCell *commandCell = NULL;
	bool hasInheritedCmds = false;
	bool isOfDifferentType = false;
*/
	/* first check whether a relation is affected */
/*	if (alterTableStatement->relation == NULL)
	{
		return false;
	}

	lockmode = AlterTableGetLockLevel(alterTableStatement->cmds);
	leftRelationId = AlterTableLookupRelation(alterTableStatement, lockmode);
	if (!OidIsValid(leftRelationId))
	{
		return false;
	}
*/
	/* Only do further exmination if it's a ALTER TABLE clause */
//	leftRelationKind = get_rel_relkind(leftRelationId);
//	if (leftRelationKind != RELKIND_RELATION)
//	{
//		return false;
//	}

	/* 
	 * Only consider parent relations.
	 */
//	if (!IsParentTable(leftRelationId))
//	{
//		return false;
//	}

	/*
	 * Iterate all the commands to see if there exists commands which 
	 * affect child table.
	 */
/*	commandList = alterTableStatement->cmds;
	foreach (commandCell, commandList)
	{
		AlterTableCmd *command = (AlterTableCmd *)lfirst(commandCell);
		AlterTableType alterTableType = command->subtype;

		switch (alterTableType)
		{
		case AT_AddConstraint:
		{
			Constraint *constraint = (Constraint *)command->def;
*/
			/* 
				 * If its a check constraint and NO INHERIT is not spefied,
				 * set hasInheritedCmds to true.
				 */
/*			if (constraint->contype == CONSTR_CHECK && !constraint->is_no_inherit)
			{

				hasInheritedCmds = true;
			}

			break;
		}
		case AT_DropConstraint:
		{
			char *relationName = NULL;
			char *relationSchemaName = NULL;
*/			/* relationName and relationSchemaName is needed by isInheritableCheckConstraint */
//			relationName = alterTableStatement->relation->relname;
//			relationSchemaName = alterTableStatement->relation->schemaname;
//			if (NULL == relationSchemaName)
//			{
//				Oid relId = RangeVarGetRelid(alterTableStatement->relation, NoLock, false);
//				relationSchemaName = get_namespace_name(get_rel_namespace(relId));
//			}

			/* 
				 * If command->name is a check constraint on relationName, and 
				 * can be inherited by children, set hasInheritedCmds to true
				 */
/*			if (isInheritableCheckConstraint(command->name,
											 relationName, relationSchemaName))
			{
				hasInheritedCmds = true;
			}
			break;
		}
		case AT_AddColumn:
		case AT_DropColumn:
		case AT_AlterColumnType:
		case AT_SetNotNull:
		case AT_DropNotNull:
		case AT_ColumnDefault:
		{
			hasInheritedCmds = true;
			break;
		}
*/
		/*
			 * All the other alter table commands will not propagate to children,
			 * so keep hasInheritedCmds false.
			 */
//		default:
//			break;
//		}

//		if (hasInheritedCmds)
//		{
//			break;
//		}
//	}

	/* In the case of local relation with at least one distributed descendant or 
	 * a distributed relation with at least one local descendant, alter table command
	 * involving inherited properties is not supported.
	 * 
	 */
//	isOfDifferentType = ExistsDifferentTypeChild(leftRelationId);
//
//	if (hasInheritedCmds && isOfDifferentType)
//	{
//		return true;
//	}
//
//	return false;
//}

/* 
 * @brief
 * This function checks if it's a "alter table rename column ... to ..."  
 * or "alter table rename constraint... to ..." clause. And In the later
 * case whether it's a check constraint whch can be inherited by children.
 * 
 * @param[in] renameStmt		rename statement
 * @return
 *		true means that it's a rename column clause or rename check constraint clause.
 */
/*
static bool
CanRenamePropagate(RenameStmt *renameStmt)
{
	if (renameStmt->renameType == OBJECT_COLUMN &&
		renameStmt->relationType == OBJECT_TABLE)
	{
		return true;
	}

	if (renameStmt->renameType == OBJECT_TABCONSTRAINT)
	{
*///		Oid objectRelationId = InvalidOid; /* SQL Object OID */
//		char *relationName = NULL;
//		char *relationSchemaName = NULL;

		/*
		 * The lock levels here should be same as the ones taken in
		 * RenameRelation(), renameatt() and RenameConstraint(). However, since all
		 * three statements have identical lock levels, we just use a single statement.
		 */
//		objectRelationId = RangeVarGetRelid(renameStmt->relation,
//											AccessExclusiveLock,
//											renameStmt->missing_ok);

		/*
		 * If the table does not exist, don't do anything here to allow UXsinoDB
		 * to throw the appropriate error or notice message later.
		 */
//		if (!OidIsValid(objectRelationId))
//		{
//			return false;
//		}

		/* relationName and relationSchemaName is needed by isInheritableCheckConstraint */
//		relationName = renameStmt->relation->relname;
//		relationSchemaName = renameStmt->relation->schemaname;
//		if (NULL == relationSchemaName)
//		{
//			Oid relId = RangeVarGetRelid(renameStmt->relation, NoLock, false);
//			relationSchemaName = get_namespace_name(get_rel_namespace(relId));
//		}

		/* 
		 * If renameStmt->subname is a check constraint on relationName, and 
		 * can be inherited by children, return true
		 */
/*		if (isInheritableCheckConstraint(renameStmt->subname,
										 relationName, relationSchemaName))
		{
			return true;
		}
	}

	return false;
}
*/
/*
 * multi_ProcessUtility is the main entry hook for implementing UXmpp-specific
 * utility behavior. Its primary responsibilities are intercepting COPY and DDL
 * commands and augmenting the coordinator's command with corresponding tasks
 * to be run on worker nodes, after suitably ensuring said commands' options
 * are fully supported by UXmpp. Much of the DDL behavior is toggled by UXmpp'
 * enable_ddl_propagation GUC. In addition to DDL and COPY, utilities such as
 * TRUNCATE and VACUUM are also supported.
 */
void
multi_ProcessUtility(PlannedStmt *pstmt,
					 const char *queryString,
#if UX_VERSION_NUM >= UX_VERSION_14
					 bool readOnlyTree,
#endif
					 ProcessUtilityContext context,
					 ParamListInfo params,
					 struct QueryEnvironment *queryEnv,
					 DestReceiver *dest,
					 QueryCompletion *completionTag)
{
	Node *parsetree;

#if UX_VERSION_NUM >= UX_VERSION_14
	if (readOnlyTree)
	{
		pstmt = copyObject(pstmt);
	}
#endif

	parsetree = pstmt->utilityStmt;

	if (IsA(parsetree, TransactionStmt))
	{
		TransactionStmt *transactionStmt = (TransactionStmt *) parsetree;

		if (context == PROCESS_UTILITY_TOPLEVEL &&
			(transactionStmt->kind == TRANS_STMT_BEGIN ||
			 transactionStmt->kind == TRANS_STMT_START))
		{
			SaveBeginCommandProperties(transactionStmt);
		}
	}

	if (IsA(parsetree, TransactionStmt) ||
		IsA(parsetree, ListenStmt) ||
		IsA(parsetree, NotifyStmt) ||
		IsA(parsetree, ExecuteStmt) ||
		IsA(parsetree, PrepareStmt) ||
		IsA(parsetree, DiscardStmt) ||
		IsA(parsetree, DeallocateStmt))
	{
		/*
		 * Skip additional checks for common commands that do not have any
		 * UXmpp-specific logic.
		 *
		 * Transaction statements (e.g. ABORT, COMMIT) can be run in aborted
		 * transactions in which case a lot of checks cannot be done safely in
		 * that state. Since we never need to intercept transaction statements,
		 * skip our checks and immediately fall into standard_ProcessUtility.
		 */
		PrevProcessUtility_compat(pstmt, queryString, false, context,
								  params, queryEnv, dest, completionTag);

		return;
	}

	bool isCreateAlterExtensionUpdateUXmppStmt = IsCreateAlterExtensionUpdateUXmppStmt(
		parsetree);
	if (EnableVersionChecks && isCreateAlterExtensionUpdateUXmppStmt)
	{
		ErrorIfUnstableCreateOrAlterExtensionStmt(parsetree);
	}

	if (IsA(parsetree, CreateExtensionStmt))
	{
		/*
		 * Uxdb forbids creating/altering other extensions from within an extension script, so we use a utility hook instead
		 * This preprocess check whether uxmpp_columnar should be installed first before uxmpp
		 */
		PreprocessCreateExtensionStmtForUXmppColumnar(parsetree);
	}

	if (!UXmppHasBeenLoaded())
	{
		/*
		 * Ensure that utility commands do not behave any differently until CREATE
		 * EXTENSION is invoked.
		 */
		PrevProcessUtility_compat(pstmt, queryString, false, context,
								  params, queryEnv, dest, completionTag);

		return;
	}
	else if (IsA(parsetree, CallStmt))
	{
		CallStmt *callStmt = (CallStmt *) parsetree;

		/*
		 * If the procedure is distributed and we are using MX then we have the
		 * possibility of calling it on the worker. If the data is located on
		 * the worker this can avoid making many network round trips.
		 */
		if (context == PROCESS_UTILITY_TOPLEVEL &&
			CallDistributedProcedureRemotely(callStmt, dest))
		{
			return;
		}

		/*
		 * Stored procedures are a bit strange in the sense that some statements
		 * are not in a transaction block, but can be rolled back. We need to
		 * make sure we send all statements in a transaction block. The
		 * StoredProcedureLevel variable signals this to the router executor
		 * and indicates how deep in the call stack we are in case of nested
		 * stored procedures.
		 */
		StoredProcedureLevel += 1;

		UX_TRY();
		{
			PrevProcessUtility_compat(pstmt, queryString, false, context,
									  params, queryEnv, dest, completionTag);

			StoredProcedureLevel -= 1;

			if (InDelegatedProcedureCall && StoredProcedureLevel == 0)
			{
				InDelegatedProcedureCall = false;
			}
		}
		UX_CATCH();
		{
			StoredProcedureLevel -= 1;

			if (InDelegatedProcedureCall && StoredProcedureLevel == 0)
			{
				InDelegatedProcedureCall = false;
			}
			UX_RE_THROW();
		}
		UX_END_TRY();

		return;
	}
	else if (IsA(parsetree, DoStmt))
	{
		/*
		 * All statements in a DO block are executed in a single transaction,
		 * so we need to keep track of whether we are inside a DO block.
		 */
		DoBlockLevel += 1;

		UX_TRY();
		{
			PrevProcessUtility_compat(pstmt, queryString, false, context,
									  params, queryEnv, dest, completionTag);

			DoBlockLevel -= 1;
		}
		UX_CATCH();
		{
			DoBlockLevel -= 1;
			UX_RE_THROW();
		}
		UX_END_TRY();

		return;
	}

	UtilityHookLevel++;

	UX_TRY();
	{
		ProcessUtilityInternal(pstmt, queryString, context, params, queryEnv, dest,
							   completionTag);

		if (UtilityHookLevel == 1)
		{
			/*
			 * When UXmpp local tables are disconnected from the foreign key graph, which
			 * can happen due to various kinds of drop commands, we immediately
			 * undistribute them at the end of the command.
			 */
			if (ShouldCheckUndistributeUXmppLocalTables())
			{
				UndistributeDisconnectedUXmppLocalTables();
			}
			ResetConstraintDropped();

			if (context == PROCESS_UTILITY_TOPLEVEL &&
				ShouldAddNewTableToMetadata(parsetree))
			{
				/*
				 * Here we need to increment command counter so that next command
				 * can see the new table.
				 */
				CommandCounterIncrement();
				CreateStmt *createTableStmt = (CreateStmt *) parsetree;
				Oid relationId = RangeVarGetRelid(createTableStmt->relation,
												  NoLock, false);

				/*
				 * Here we set autoConverted to false, since the user explicitly
				 * wants these tables to be added to metadata, by setting the
				 * GUC use_uxmpp_managed_tables to true.
				 */
				bool autoConverted = false;
				bool cascade = true;
				CreateUXmppLocalTable(relationId, cascade, autoConverted);
			}
		}

		UtilityHookLevel--;
	}
	UX_CATCH();
	{
		if (UtilityHookLevel == 1)
		{
			ResetConstraintDropped();
		}

		UtilityHookLevel--;

		UX_RE_THROW();
	}
	UX_END_TRY();
}

/*
 * typeDependentDistributionColumn checks whether the given type has a dependency
 * to a UXMPP table as the type of the table's distribution column
 * If there exists at least one, it returns the first object seen in the list.
 * Added by houjiaxing for #169089 at 2023/1/11, reviewer:huyuanni
 */
static ObjectAddress *
typeDependentDistributionColumn(Oid typeId)
{
	ObjectAddress *distTableAndColumn = NULL;
	ScanKeyData key[2];
	HeapTuple tup;
	Relation depRel = table_open(DependRelationId, AccessShareLock);

	ScanKeyInit(&key[0],
				Anum_ux_depend_refclassid,
				BTEqualStrategyNumber, F_OIDEQ,
				ObjectIdGetDatum(TypeRelationId));
	ScanKeyInit(&key[1],
				Anum_ux_depend_refobjid,
				BTEqualStrategyNumber, F_OIDEQ,
				ObjectIdGetDatum(typeId));

	SysScanDesc scan = systable_beginscan(depRel, DependReferenceIndexId, true,
										  NULL, 2, key);

	/* Traverse ux_depend according to type oid. */
	while (HeapTupleIsValid(tup = systable_getnext(scan)))
	{
		Form_ux_depend uxDependEntry = (Form_ux_depend) GETSTRUCT(tup);

		if (uxDependEntry->classid == RelationRelationId &&
			get_rel_relkind(uxDependEntry->objid) == RELKIND_RELATION &&
			IsUXmppTable(uxDependEntry->objid))
		{
			Var *partitionColumn = DistPartitionKey(uxDependEntry->objid);
			if (partitionColumn != NULL &&
				partitionColumn->varattno == uxDependEntry->objsubid)
			{
				distTableAndColumn = palloc0(sizeof(ObjectAddress));
				ObjectAddressSubSet(*distTableAndColumn, RelationRelationId,
									uxDependEntry->objid, uxDependEntry->objsubid);
				break;
			}
		}
	}

	systable_endscan(scan);
	table_close(depRel, AccessShareLock);

	return distTableAndColumn;
}
/*
 * Confirm whether the target object to be dropped is used
 * in the distribution column by traversing the system table.
 * If yes,  it errors out.
 * Added by houjiaxing for #169089 at 2023/1/11, reviewer:huyuanni
 */
static void 
DisallowDistributionColumnType(DropStmt *dropstmt)
{
	ListCell   *cell;
	foreach(cell, dropstmt->objects)
	{
		Node *object = lfirst(cell);
		Relation relation = NULL;

		/* Get an ObjectAddress for the type. */
		ObjectAddress typeAddress = get_object_address(OBJECT_TYPE,
													   object,
													   &relation,
													   AccessExclusiveLock,
													   dropstmt->missing_ok);

		ObjectAddress *distTableAndColumn = typeDependentDistributionColumn(
			typeAddress.objectId);

		/*
		 * If distTableAndColumn not empty, construct an error report.
		 * If empty, means that no distribution column depends on this type.
		 */
		if (distTableAndColumn != NULL)
		{
			Oid distTableId = distTableAndColumn->objectId;
			int32 attNum = distTableAndColumn->objectSubId;

			HeapTuple attTuple = SearchSysCacheAttNum(distTableId, attNum);
			Form_ux_attribute targetAttr = (Form_ux_attribute) GETSTRUCT(attTuple);
			char *columnName = NameStr(targetAttr->attname);
			ReleaseSysCache(attTuple);

			TypeName *typeName = castNode(TypeName, object);
			Oid typeOid = LookupTypeNameOid(NULL, typeName, false);
			const char *identifier = format_type_be_qualified(typeOid);

			ereport(ERROR,
					(errmsg("Can't drop domain/type \"%s\" "
							"because it is used in the partition column \"%s\" "
							"of UXMPP table \"%s\"",
							identifier, columnName, get_rel_name(distTableId))));
		}
	}
}

/*
 * ProcessUtilityInternal is a helper function for multi_ProcessUtility where majority
 * of the UXmpp specific utility statements are handled here. The distinction between
 * both functions is that UXmpp_ProcessUtility does not handle CALL and DO statements.
 * The reason for the distinction is implemented to be able to find the "top-level" DDL
 * commands (not internal/cascading ones). UtilityHookLevel variable is used to achieve
 * this goal.
 */
static void
ProcessUtilityInternal(PlannedStmt *pstmt,
					   const char *queryString,
					   ProcessUtilityContext context,
					   ParamListInfo params,
					   struct QueryEnvironment *queryEnv,
					   DestReceiver *dest,
					   QueryCompletion *completionTag)
{
	Node *parsetree = pstmt->utilityStmt;
	List *ddlJobs = NIL;
	DistOpsValidationState distOpsValidationState = HasNoneValidObject;

	if (IsA(parsetree, ExplainStmt) &&
		IsA(((ExplainStmt *) parsetree)->query, Query))
	{
		ExplainStmt *explainStmt = (ExplainStmt *) parsetree;

		if (IsTransactionBlock())
		{
			bool analyze = false;

			DefElem *option = NULL;
			foreach_ptr(option, explainStmt->options)
			{
				/* Added by huyn,houjx for #159815, 2022/10/27  reviewer:limenglin,wangbocai */
				if (ux_strcasecmp(option->defname, "analyze") == 0)
				{
					analyze = defGetBoolean(option);
				}

				/* don't "break", as explain.c will use the last value */
			}

			if (analyze)
			{
				/*
				 * Since we cannot execute EXPLAIN ANALYZE locally, we
				 * cannot continue.
				 */
				ErrorIfTransactionAccessedPlacementsLocally();
			}
		}

		/*
		 * EXPLAIN ANALYZE is tricky with local execution, and there is not
		 * much difference between the local and distributed execution in terms
		 * of the actual EXPLAIN output.
		 *
		 * TODO: It might be nice to have a way to show that the query is locally
		 * executed. Shall we add a INFO output?
		 */
		DisableLocalExecution();
	}

	if (IsA(parsetree, CreateSubscriptionStmt))
	{
		CreateSubscriptionStmt *createSubStmt = (CreateSubscriptionStmt *) parsetree;

		parsetree = ProcessCreateSubscriptionStmt(createSubStmt);
	}

	/*
	 * For security and reliability reasons we disallow altering and dropping
	 * subscriptions created by uxmpp by non superusers. We could probably
	 * disallow this for all subscriptions without issues. But out of an
	 * abundance of caution for breaking subscription logic created by users
	 * for other purposes, we only disallow it for the subscriptions that we
	 * create i.e. ones that start with "uxmpp_".
	 */
	if (IsA(parsetree, AlterSubscriptionStmt))
	{
		AlterSubscriptionStmt *alterSubStmt = (AlterSubscriptionStmt *) parsetree;
		if (!superuser() &&
			StringStartsWith(alterSubStmt->subname, "uxmpp_"))
		{
			ereport(ERROR, (
						errcode(ERRCODE_INSUFFICIENT_PRIVILEGE),
						errmsg(
							"Only superusers can alter subscriptions that are created by uxmpp")));
		}
	}

	if (IsA(parsetree, DropSubscriptionStmt))
	{
		DropSubscriptionStmt *dropSubStmt = (DropSubscriptionStmt *) parsetree;
		if (!superuser() &&
			StringStartsWith(dropSubStmt->subname, "uxmpp_"))
		{
			ereport(ERROR, (
						errcode(ERRCODE_INSUFFICIENT_PRIVILEGE),
						errmsg(
							"Only superusers can drop subscriptions that are created by uxmpp")));
		}
	}

	/*
	 * Process SET LOCAL and SET TRANSACTION statements in multi-statement
	 * transactions.
	 */
	if (IsA(parsetree, VariableSetStmt))
	{
		VariableSetStmt *setStmt = (VariableSetStmt *) parsetree;

		/* at present, we only implement the NONE and LOCAL behaviors */
		AssertState(PropagateSetCommands == PROPSETCMD_NONE ||
					PropagateSetCommands == PROPSETCMD_LOCAL);

		if (IsMultiStatementTransaction() && ShouldPropagateSetCommand(setStmt))
		{
			PostprocessVariableSetStmt(setStmt, queryString);
		}
	}

	if (IsA(parsetree, CopyStmt))
	{
		MemoryContext planContext = GetMemoryChunkContext(parsetree);

		parsetree = copyObject(parsetree);
		parsetree = ProcessCopyStmt((CopyStmt *) parsetree, completionTag, queryString);

		if (parsetree == NULL)
		{
			return;
		}

		MemoryContext previousContext = MemoryContextSwitchTo(planContext);
		parsetree = copyObject(parsetree);
		MemoryContextSwitchTo(previousContext);

		/*
		 * we need to set the parsetree here already as we copy and replace the original
		 * parsetree during ddl propagation. In reality we need to refactor the code above
		 * to not juggle copy the parsetree and leak it to a potential cache above the
		 * utility hook.
		 */
		pstmt->utilityStmt = parsetree;
	}

	/* we're mostly in DDL (and VACUUM/TRUNCATE) territory at this point... */

	if (IsA(parsetree, CreateSeqStmt))
	{
		ErrorIfUnsupportedSeqStmt((CreateSeqStmt *) parsetree);
	}

	if (IsA(parsetree, AlterSeqStmt))
	{
		ErrorIfDistributedAlterSeqOwnedBy((AlterSeqStmt *) parsetree);
	}

	if (IsA(parsetree, TruncateStmt))
	{
		PreprocessTruncateStatement((TruncateStmt *) parsetree);
	}

	if (IsA(parsetree, LockStmt))
	{
		/*
		 * PreprocessLockStatement might lock the relations locally if the
		 * node executing the command is in ux_dist_node. Even though the process
		 * utility will re-acquire the locks across the same relations if the node
		 * is in the metadata (in the ux_dist_node table) that should not be a problem,
		 * plus it ensures consistent locking order between the nodes.
		 */
		PreprocessLockStatement((LockStmt *) parsetree, context);
	}

	/*
	 * We only process ALTER TABLE ... ATTACH PARTITION commands in the function below
	 * and distribute the partition if necessary.
	 */
	if (IsA(parsetree, AlterTableStmt))
	{
		AlterTableStmt *alterTableStatement = (AlterTableStmt *) parsetree;

		PreprocessAlterTableStmtAttachPartition(alterTableStatement, queryString);
		//[BELOW] Added by Jiao Lanlan for #60280 "support alter table inherit" on 10/29,2019
		//ProcessAlterTableStmtAlterInherit(alterTableStatement);
		//[BELOW] Added by Jiao Lanlan for #60280 "support alter table inherit" on 10/29,2019
	}

	/* only generate worker DDLJobs if propagation is enabled */
	const DistributeObjectOps *ops = NULL;
	if (EnableDDLPropagation)
	{
		/* copy planned statement since we might scribble on it or its utilityStmt */
		pstmt = copyObject(pstmt);
		parsetree = pstmt->utilityStmt;
		
		//if (IsA(parsetree, AlterTableStmt))
		//{
		//	AlterTableStmt *alterTableStmt = (AlterTableStmt *)parsetree;
		//	if (alterTableStmt->objtype == OBJECT_TABLE ||
		//		alterTableStmt->objtype == OBJECT_INDEX)
		//	{
				/*
				 * ----BELOW----
				 * Added by Jiao Lanlan for #65125 "any changes in data defination and check 
				 * constraints is not allowed if both local table and distributed table exist
				 * in the inheritance hierarchy" on 12/24,2019
				 */
				/*
				 * For a coordinator node, several checks must be made to determine
				 * whether this alter table command is supported.
				 */
		/*		if (IsCoordinator() && IsAlterTableCommandUnSupported(alterTableStmt))
				{
					LOCKMODE lockmode = 0;
					Oid relid = InvalidOid;

					lockmode = AlterTableGetLockLevel(alterTableStmt->cmds);
					relid = AlterTableLookupRelation(alterTableStmt, lockmode);

					ereport(ERROR, (errcode(ERRCODE_FEATURE_NOT_SUPPORTED),
									errmsg("unsupported ALTER TABLE statement."),
									errhint("\"%s\" and its descendant must be all distributed"
											" or all local.",
											get_rel_name(relid))));
				}
		*/
				/*
				 * Added by Jiao Lanlan for #65125 "any changes in data defination and check 
				 * constraints is not allowed if both local table and distributed table exist
				 * in the inheritance hierarchy" on 12/24,2019
				 * ----ABOVE----
				 */
		//	}
		//}
		//if (IsA(parsetree, RenameStmt))
		//{
			/*
			 * ----BELOW----
			 * Added by Jiao Lanlan for #65125 "any changes in data defination and check 
			 * constraints is not allowed if both local table and distributed table exist
			 * in the inheritance hierarchy" on 12/24,2019
			 */
			/*
			 * For a coordinator node, several checks must be made to determine
			 * whether this rename command is supported.
			 */
		//	if (IsCoordinator() && IsRenameCommandUnSupported((RenameStmt *)parsetree))
		//	{
		//		Oid objectRelationId = InvalidOid; /* SQL Object OID */

		//		RenameStmt *stmt = (RenameStmt *)parsetree;

		//		objectRelationId = RangeVarGetRelid(stmt->relation,
		//											AccessExclusiveLock,
		//											stmt->missing_ok);
		//		ereport(ERROR, (errcode(ERRCODE_FEATURE_NOT_SUPPORTED),
		//						errmsg("unsupported RENAME statement."),
		//						errhint("\"%s\" and its descendant must be all distributed"
		//								" or all local.",
		//								get_rel_name(objectRelationId))));
		//	}
			/*
			 * Added by Jiao Lanlan for #65125 "any changes in data defination and check 
			 * constraints is not allowed if both local table and distributed table exist
			 * in the inheritance hierarchy" on 12/24,2019
			 * ----ABOVE----
			 */
		//}
		
		ops = GetDistributeObjectOps(parsetree);

		/*
		 * Preprocess and qualify steps can cause ux tests to fail because of the
		 * unwanted uxmpp related warnings or early error logs related to invalid address.
		 * Therefore, we first check if any address in the given statement is valid.
		 * Then, we do not execute qualify and preprocess if none of the addresses are valid
		 * or any address violates ownership rules to prevent before-mentioned uxmpp related
		 * messages. UX will complain about the invalid address or ownership violation, so we
		 * are safe to not execute qualify and preprocess. Also note that we should not guard
		 * any step after standardProcess_Utility with the enum state distOpsValidationState
		 * because UX would have already failed the transaction.
		 */
		distOpsValidationState = DistOpsValidityState(parsetree, ops);

		/*
		 * For some statements UXmpp defines a Qualify function. The goal of this function
		 * is to take any ambiguity from the statement that is contextual on either the
		 * search_path or current settings.
		 * Instead of relying on the search_path and settings we replace any deduced bits
		 * and fill them out how uxdb would resolve them. This makes subsequent
		 * deserialize calls for the statement portable to other uxdb servers, the
		 * workers in our case.
		 * If there are no valid objects or any object violates ownership, let's skip
		 * the qualify and preprocess, and do not diverge from Uxdb in terms of
		 * error messages.
		 */
		if (ops && ops->qualify && DistOpsInValidState(distOpsValidationState))
		{
			ops->qualify(parsetree);
		}

		if (ops && ops->preprocess && DistOpsInValidState(distOpsValidationState))
		{
			ddlJobs = ops->preprocess(parsetree, queryString, context);
		}
	}
	else
	{
		/*
		 * uxmpp.enable_ddl_propagation is disabled, which means that UXsinoDB
		 * should handle the DDL command on a distributed table directly, without
		 * UXmpp intervening. The only exception is partition column drop, in
		 * which case we error out. Advanced UXmpp users use this to implement their
		 * own DDL propagation. We also use it to avoid re-propagating DDL commands
		 * when changing MX tables on workers. Below, we also make sure that DDL
		 * commands don't run queries that might get intercepted by UXmpp and error
		 * out during planning, specifically we skip validation in foreign keys.
		 */

		if (IsA(parsetree, AlterTableStmt))
		{
			AlterTableStmt *alterTableStmt = (AlterTableStmt *) parsetree;
			if (AlterTableStmtObjType_compat(alterTableStmt) == OBJECT_TABLE ||
				AlterTableStmtObjType_compat(alterTableStmt) == OBJECT_FOREIGN_TABLE)
			{
				ErrorIfAlterDropsPartitionColumn(alterTableStmt);

				/*
				 * When issuing an ALTER TABLE ... ADD FOREIGN KEY command, the
				 * the validation step should be skipped on the distributed table.
				 * Therefore, we check whether the given ALTER TABLE statement is a
				 * FOREIGN KEY constraint and if so disable the validation step.
				 * Note validation is done on the shard level when DDL propagation
				 * is enabled. The following eagerly executes some tasks on workers.
				 */
				SkipForeignKeyValidationIfConstraintIsFkey(alterTableStmt, false);
			}
		}
	}

	/*
	 * If we've explicitly set the uxmpp.skip_constraint_validation GUC, then
	 * we skip validation of any added constraints.
	 */
	if (IsA(parsetree, AlterTableStmt) && SkipConstraintValidation)
	{
		AlterTableStmt *alterTableStmt = (AlterTableStmt *) parsetree;
		AlterTableCmd *command = NULL;
		foreach_ptr(command, alterTableStmt->cmds)
		{
			AlterTableType alterTableType = command->subtype;

			/*
			 * XXX: In theory we could probably use this GUC to skip validation
			 * of VALIDATE CONSTRAINT and ALTER CONSTRAINT too. But currently
			 * this is not needed, so we make its behaviour only apply to ADD
			 * CONSTRAINT.
			 */
			if (alterTableType == AT_AddConstraint)
			{
				Constraint *constraint = (Constraint *) command->def;
				constraint->skip_validation = true;
			}
		}
	}

	/* inform the user about potential caveats */
	if (IsA(parsetree, CreatedbStmt))
	{
		if (EnableUnsupportedFeatureMessages)
		{
			ereport(NOTICE, (errmsg("UXmpp partially supports CREATE DATABASE for "
									"distributed databases"),
							 errdetail("UXmpp does not propagate CREATE DATABASE "
									   "command to workers"),
							 errhint("You can manually create a database and its "
									 "extensions on workers.")));
		}
	}
	else if (IsA(parsetree, CreateRoleStmt) && !EnableCreateRolePropagation)
	{
		ereport(NOTICE, (errmsg("not propagating CREATE ROLE/USER commands to worker"
								" nodes"),
						 errhint("Connect to worker nodes directly to manually create all"
								 " necessary users and roles.")));
	}

	/*
	 * Make sure that on DROP DATABASE we terminate the background daemon
	 * associated with it.
	 */
	if (IsA(parsetree, DropdbStmt))
	{
		const bool missingOK = true;
		DropdbStmt *dropDbStatement = (DropdbStmt *) parsetree;
		char *dbname = dropDbStatement->dbname;
		Oid databaseOid = get_database_oid(dbname, missingOK);

		if (OidIsValid(databaseOid))
		{
			StopMaintenanceDaemon(databaseOid);
		}
	}

		/* Added by houjiaxing for #169089 at 2022/11/25, reviewer:huyuanni */
	if (IsA(parsetree, DropStmt))
	{
		DropStmt *dropStatement = (DropStmt *) parsetree;

		if ((dropStatement->removeType == OBJECT_DOMAIN
		|| dropStatement->removeType == OBJECT_TYPE)
		&& dropStatement->behavior == DROP_CASCADE)
			DisallowDistributionColumnType(dropStatement);
	}
	
	if (IsDropUXmppExtensionStmt(parsetree))
	{
		StopMaintenanceDaemon(MyDatabaseId);
	}

	/*
	 * Make sure that dropping the role deletes the ux_dist_object entries. There is a
	 * separate logic for roles, since roles are not included as dropped objects in the
	 * drop event trigger. To handle it both on worker and coordinator nodes, it is not
	 * implemented as a part of process functions but here.
	 */
	if (IsA(parsetree, DropRoleStmt))
	{
		DropRoleStmt *stmt = castNode(DropRoleStmt, parsetree);
		List *allDropRoles = stmt->roles;

		List *distributedDropRoles = FilterDistributedRoles(allDropRoles);
		if (list_length(distributedDropRoles) > 0)
		{
			UnmarkRolesDistributed(distributedDropRoles);
		}
	}

	pstmt->utilityStmt = parsetree;

	UX_TRY();
	{
		IncrementUtilityHookCountersIfNecessary(parsetree);

		/*
		 * Check if we are running ALTER EXTENSION uxmpp UPDATE (TO "<version>") command and
		 * the available version is different than the current version of UXmpp. In this case,
		 * ALTER EXTENSION uxmpp UPDATE command can actually update UXmpp to a new version.
		 */
		bool isCreateAlterExtensionUpdateUXmppStmt =
			IsCreateAlterExtensionUpdateUXmppStmt(parsetree);
		bool isAlterExtensionUpdateUXmppStmt = isCreateAlterExtensionUpdateUXmppStmt &&
											   IsA(parsetree, AlterExtensionStmt);

		bool uxmppCanBeUpdatedToAvailableVersion = false;

		if (isAlterExtensionUpdateUXmppStmt)
		{
			uxmppCanBeUpdatedToAvailableVersion = !InstalledAndAvailableVersionsSame();

			/*
			 * Check whether need to install/drop uxmpp_columnar when upgrade/downgrade uxmpp
			 */
			PreprocessAlterExtensionUXmppStmtForUXmppColumnar(parsetree);
		}

		PrevProcessUtility_compat(pstmt, queryString, false, context,
								  params, queryEnv, dest, completionTag);

		if (isAlterExtensionUpdateUXmppStmt)
		{
			/*
			 * Post process, upgrade uxmpp_columnar from fake internal version to normal version if upgrade uxmpp
			 * or drop uxmpp_columnar fake version when downgrade uxmpp to older version that do not support
			 * uxmpp_columnar
			 */
			PostprocessAlterExtensionUXmppStmtForUXmppColumnar(parsetree);
		}

		/*
		 * if we are running ALTER EXTENSION uxmpp UPDATE (to "<version>") command, we may need
		 * to mark existing objects as distributed depending on the "version" parameter if
		 * specified in "ALTER EXTENSION uxmpp UPDATE" command
		 */
		if (isAlterExtensionUpdateUXmppStmt && uxmppCanBeUpdatedToAvailableVersion)
		{
			PostprocessAlterExtensionUXmppUpdateStmt(parsetree);
		}

		PostStandardProcessUtility(parsetree);
	}
	UX_CATCH();
	{
		PostStandardProcessUtility(parsetree);

		UX_RE_THROW();
	}
	UX_END_TRY();

	/*
	 * Post process for ddl statements
	 */
	if (EnableDDLPropagation)
	{
		if (ops && ops->postprocess)
		{
			List *processJobs = ops->postprocess(parsetree, queryString);

			if (processJobs)
			{
				Assert(ddlJobs == NIL); /* jobs should not have been set before */
				ddlJobs = processJobs;
			}
		}

		if (IsA(parsetree, RenameStmt) && ((RenameStmt *) parsetree)->renameType ==
			OBJECT_ROLE && EnableAlterRolePropagation)
		{
			if (EnableUnsupportedFeatureMessages)
			{
				ereport(NOTICE, (errmsg(
									 "not propagating ALTER ROLE ... RENAME TO commands "
									 "to worker nodes"),
								 errhint("Connect to worker nodes directly to manually "
										 "rename the role")));
			}
		}
	}

	if (IsA(parsetree, CreateStmt))
	{
		CreateStmt *createStatement = (CreateStmt *) parsetree;

		PostprocessCreateTableStmt(createStatement, queryString);
	}

	if (IsA(parsetree, CreateForeignTableStmt))
	{
		CreateForeignTableStmt *createForeignTableStmt =
			(CreateForeignTableStmt *) parsetree;

		PostprocessAlterTableStmtAttachPartition(alterTableStatement, queryString);
	}

	/* after local command has completed, finish by executing worker DDLJobs, if any */
	if (ddlJobs != NIL)
	{
		if (IsA(parsetree, AlterTableStmt))
		{
			PostprocessAlterTableStmt(castNode(AlterTableStmt, parsetree));
		}
		if (IsA(parsetree, GrantStmt))
		{
			GrantStmt *grantStmt = (GrantStmt *) parsetree;
			if (grantStmt->targtype == ACL_TARGET_ALL_IN_SCHEMA)
			{
				/*
				 * Grant .. IN SCHEMA causes a deadlock if we don't use local execution
				 * because standard process utility processes the shard placements as well
				 * and the row-level locks in ux_class will not be released until the current
				 * transaction commits. We could skip the local shard placements after standard
				 * process utility, but for simplicity we just prefer using local execution.
				 */
				SetLocalExecutionStatus(LOCAL_EXECUTION_REQUIRED);
			}
		}

		DDLJob *ddlJob = NULL;
		foreach_ptr(ddlJob, ddlJobs)
		{
			ExecuteDistributedDDLJob(ddlJob);
		}

		if (IsA(parsetree, AlterTableStmt))
		{
			/*
			 * This postprocess needs to be done after the distributed ddl jobs have
			 * been executed in the workers, hence is separate from PostprocessAlterTableStmt.
			 * We might have wrong index names generated on indexes of shards of partitions,
			 * so we perform the relevant checks and index renaming here.
			 */
			FixAlterTableStmtIndexNames(castNode(AlterTableStmt, parsetree));
		}

		/*
		 * For CREATE/DROP/REINDEX CONCURRENTLY we mark the index as valid
		 * after successfully completing the distributed DDL job.
		 */
		if (IsA(parsetree, IndexStmt))
		{
			IndexStmt *indexStmt = (IndexStmt *) parsetree;

			if (indexStmt->concurrent)
			{
				/* no failures during CONCURRENTLY, mark the index as valid */
				MarkIndexValid(indexStmt);
			}

			/*
			 * We make sure schema name is not null in the PreprocessIndexStmt.
			 */
			Oid schemaId = get_namespace_oid(indexStmt->relation->schemaname, true);
			Oid relationId = get_relname_relid(indexStmt->relation->relname, schemaId);

			/*
			 * If this a partitioned table, and CREATE INDEX was not run with ONLY,
			 * we have wrong index names generated on indexes of shards of
			 * partitions of this table, so we should fix them.
			 */
			if (IsUXmppTable(relationId) && PartitionedTable(relationId) &&
				indexStmt->relation->inh)
			{
				/* only fix this specific index */
				Oid indexRelationId =
					get_relname_relid(indexStmt->idxname, schemaId);

				FixPartitionShardIndexNames(relationId, indexRelationId);
			}
		}

		/*
		 * Since we must have objects on workers before distributing them,
		 * mark object distributed as the last step.
		 */
		if (ops && ops->markDistributed)
		{
			List *addresses = GetObjectAddressListFromParseTree(parsetree, false, true);
			ObjectAddress *address = NULL;
			foreach_ptr(address, addresses)
			{
				MarkObjectDistributed(address);
			}
		}
	}

	if (!IsDropUXmppExtensionStmt(parsetree) && !IsA(parsetree, DropdbStmt))
	{
		/*
		 * Ensure value is valid, we can't do some checks during CREATE
		 * EXTENSION. This is important to register some invalidation callbacks.
		 */
		UXmppHasBeenLoaded(); /* lgtm[cpp/return-value-ignored] */
	}
}


/*
 * UndistributeDisconnectedUXmppLocalTables undistributes uxmpp local tables that
 * are not connected to any reference tables via their individual foreign key
 * subgraphs. Note that this function undistributes only the auto-converted tables,
 * i.e the ones that are converted by UXmpp by cascading through foreign keys.
 */
void
UndistributeDisconnectedUXmppLocalTables(void)
{
	List *uxmppLocalTableIdList = UXmppTableTypeIdList(UXMPP_LOCAL_TABLE);
	uxmppLocalTableIdList = SortList(uxmppLocalTableIdList, CompareOids);

	Oid uxmppLocalTableId = InvalidOid;
	foreach_oid(uxmppLocalTableId, uxmppLocalTableIdList)
	{
		/* acquire ShareRowExclusiveLock to prevent concurrent foreign key creation */
		LOCKMODE lockMode = ShareRowExclusiveLock;
		LockRelationOid(uxmppLocalTableId, lockMode);

		HeapTuple heapTuple =
			SearchSysCache1(RELOID, ObjectIdGetDatum(uxmppLocalTableId));
		if (!HeapTupleIsValid(heapTuple))
		{
			/*
			 * UndistributeTable drops relation, skip if already undistributed
			 * via cascade.
			 */
			continue;
		}
		ReleaseSysCache(heapTuple);

		if (PartitionTable(uxmppLocalTableId))
		{
			/* we skip here, we'll undistribute from the parent if necessary */
			UnlockRelationOid(uxmppLocalTableId, lockMode);
			continue;
		}

		if (!ShouldUndistributeUXmppLocalTable(uxmppLocalTableId))
		{
			/* still connected to a reference table, skip it */
			UnlockRelationOid(uxmppLocalTableId, lockMode);
			continue;
		}

		/*
		 * UXmpp local table is not connected to any reference tables, then
		 * undistribute it via cascade. Here, instead of first dropping foreing
		 * keys then undistributing the table, we just set cascadeViaForeignKeys
		 * to true for simplicity.
		 *
		 * We suppress notices messages not to be too verbose. On the other hand,
		 * as UndistributeTable moves data to a new table, we want to inform user
		 * as it might take some time.
		 */
		ereport(NOTICE, (errmsg("removing table %s from metadata as it is not "
								"connected to any reference tables via foreign keys",
								generate_qualified_relation_name(uxmppLocalTableId))));
		TableConversionParameters params = {
			.relationId = uxmppLocalTableId,
			.cascadeViaForeignKeys = true,
			.suppressNoticeMessages = true
		};
		UndistributeTable(&params);
	}
}


/*
 * ShouldCheckUndistributeUXmppLocalTables returns true if we might need to check
 * uxmpp local tables for undistributing automatically.
 */
static bool
ShouldCheckUndistributeUXmppLocalTables(void)
{
	if (!ConstraintDropped)
	{
		/*
		 * uxmpp_drop_trigger executes notify_constraint_dropped to set
		 * ConstraintDropped to true, which means that last command dropped
		 * a table constraint.
		 */
		return false;
	}

	if (!UXmppHasBeenLoaded())
	{
		/*
		 * If we are dropping uxmpp, we should not try to undistribute uxmpp
		 * local tables as they will also be dropped.
		 */
		return false;
	}

	if (!InCoordinatedTransaction())
	{
		/* not interacting with any UXmpp objects */
		return false;
	}

	if (IsUXmppInternalBackend() || IsRebalancerInternalBackend())
	{
		/* connection from the coordinator operating on a shard */
		return false;
	}

	if (!ShouldEnableLocalReferenceForeignKeys())
	{
		/*
		 * If foreign keys between reference tables and local tables are
		 * disabled, then user might be using uxmpp_add_local_table_to_metadata for
		 * their own purposes. In that case, we should not undistribute
		 * uxmpp local tables.
		 */
		return false;
	}

	if (!IsCoordinator())
	{
		/* we should not perform this operation in worker nodes */
		return false;
	}

	return true;
}


/*
 * ShouldAddNewTableToMetadata takes a Node* and returns true if we need to add a
 * newly created table to metadata, false otherwise.
 * This function checks whether the given Node* is a CREATE TABLE statement.
 * For partitions and temporary tables, ShouldAddNewTableToMetadata returns false.
 * For other tables created, returns true, if we are on a coordinator that is added
 * as worker, and ofcourse, if the GUC use_uxmpp_managed_tables is set to on.
 */
static bool
ShouldAddNewTableToMetadata(Node *parsetree)
{
	CreateStmt *createTableStmt;

	if (IsA(parsetree, CreateStmt))
	{
		createTableStmt = (CreateStmt *) parsetree;
	}
	else if (IsA(parsetree, CreateForeignTableStmt))
	{
		CreateForeignTableStmt *createForeignTableStmt =
			(CreateForeignTableStmt *) parsetree;
		createTableStmt = (CreateStmt *) &(createForeignTableStmt->base);
	}
	else
	{
		/* if the command is not CREATE [FOREIGN] TABLE, we can early return false */
		return false;
	}

	/* modified by hlx for #172178, 2023.8.3 reviewer:yuangzh&wangbc */
	if (createTableStmt->relation->relpersistence == RELPERSISTENCE_TEMP ||
			createTableStmt->partbound != NULL ||
				createTableStmt->relation->relpersistence == RELPERSISTENCE_GLOBAL_TEMP)
	{
		/*
		 * Shouldn't add table to metadata if it's a temp table, or a partition.
		 * Creating partitions of a table that is added to metadata is already handled.
		 */
		return false;
	}

	if (AddAllLocalTablesToMetadata && !IsBinaryUpgrade &&
		IsCoordinator() && CoordinatorAddedAsWorkerNode())
	{
		/*
		 * We have verified that the GUC is set to true, and we are not uuxrading,
		 * and we are on the coordinator that is added as worker node.
		 * So return true here, to add this newly created table to metadata.
		 */
		return true;
	}

	return false;
}


/*
 * NotifyUtilityHookConstraintDropped sets ConstraintDropped to true to tell us
 * last command dropped a table constraint.
 */
void
NotifyUtilityHookConstraintDropped(void)
{
	ConstraintDropped = true;
}


/*
 * ResetConstraintDropped sets ConstraintDropped to false.
 */
void
ResetConstraintDropped(void)
{
	ConstraintDropped = false;
}


/*
 * IsDropSchemaOrDB returns true if parsetree represents DROP SCHEMA ...or
 * a DROP DATABASE.
 */
static bool
IsDropSchemaOrDB(Node *parsetree)
{
	if (!IsA(parsetree, DropStmt))
	{
		return false;
	}

	DropStmt *dropStatement = (DropStmt *) parsetree;
	return (dropStatement->removeType == OBJECT_SCHEMA) ||
		   (dropStatement->removeType == OBJECT_DATABASE);
}


/*
 * ExecuteDistributedDDLJob simply executes a provided DDLJob in a distributed trans-
 * action, including metadata sync if needed. If the multi shard commit protocol is
 * in its default value of '1pc', then a notice message indicating that '2pc' might be
 * used for extra safety. In the commit protocol, a BEGIN is sent after connection to
 * each shard placement and COMMIT/ROLLBACK is handled by
 * CoordinatedTransactionCallback function.
 *
 * The function errors out if the node is not the coordinator or if the DDL is on
 * a partitioned table which has replication factor > 1.
 *
 */
void
ExecuteDistributedDDLJob(DDLJob *ddlJob)
{
	bool shouldSyncMetadata = false;

	EnsureCoordinator();

	ObjectAddress targetObjectAddress = ddlJob->targetObjectAddress;

	if (OidIsValid(targetObjectAddress.classId))
	{
		/*
		 * Only for ddlJobs that are targetting an object we want to sync
		 * its metadata.
		 */
		shouldSyncMetadata = ShouldSyncUserCommandForObject(targetObjectAddress);

		if (targetObjectAddress.classId == RelationRelationId)
		{
			EnsurePartitionTableNotReplicated(targetObjectAddress.objectId);
		}
	}

	bool localExecutionSupported = true;

	if (!TaskListCannotBeExecutedInTransaction(ddlJob->taskList))
	{
		if (shouldSyncMetadata)
		{
			SendCommandToWorkersWithMetadata(DISABLE_DDL_PROPAGATION);

			char *currentSearchPath = CurrentSearchPath();

			/*
			 * Given that we're relaying the query to the worker nodes directly,
			 * we should set the search path exactly the same when necessary.
			 */
			if (currentSearchPath != NULL)
			{
				SendCommandToWorkersWithMetadata(
					psprintf("SET LOCAL search_path TO %s;", currentSearchPath));
			}

			if (ddlJob->metadataSyncCommand != NULL)
			{
				SendCommandToWorkersWithMetadata((char *) ddlJob->metadataSyncCommand);
			}
		}

		ExecuteUtilityTaskList(ddlJob->taskList, localExecutionSupported);
	}
	else
	{
		localExecutionSupported = false;

		/*
		 * Start a new transaction to make sure CONCURRENTLY commands
		 * on localhost do not block waiting for this transaction to finish.
		 *
		 * In addition to doing that, we also need to tell other backends
		 * --including the ones spawned for connections opened to localhost to
		 * build indexes on shards of this relation-- that concurrent index
		 * builds can safely ignore us.
		 *
		 * Normally, DefineIndex() only does that if index doesn't have any
		 * predicates (i.e.: where clause) and no index expressions at all.
		 * However, now that we already called standard process utility,
		 * index build on the shell table is finished anyway.
		 *
		 * The reason behind doing so is that we cannot guarantee not
		 * grabbing any snapshots via adaptive executor, and the backends
		 * creating indexes on local shards (if any) might block on waiting
		 * for current xact of the current backend to finish, which would
		 * cause self deadlocks that are not detectable.
		 */
		if (ddlJob->startNewTransaction)
		{
#if UX_VERSION_NUM < 140000

			/*
			 * Older versions of uxdb doesn't have PROC_IN_SAFE_IC flag
			 * so we cannot use set_indexsafe_procflags in those versions.
			 *
			 * For this reason, we do our best to ensure not grabbing any
			 * snapshots later in the executor.
			 */

			/*
			 * If cache is not populated, system catalog lookups will cause
			 * the xmin of current backend to change. Then the last phase
			 * of CREATE INDEX CONCURRENTLY, which is in a separate backend,
			 * will hang waiting for our backend and result in a deadlock.
			 *
			 * We populate the cache before starting the next transaction to
			 * avoid this. Most of the metadata has already been resolved in
			 * planning phase, we only need to lookup metadata needed for
			 * connection establishment.
			 */
			(void) CurrentDatabaseName();

			/*
			 * ConnParams (AuthInfo and PoolInfo) gets a snapshot, which
			 * will blocks the remote connections to localhost. Hence we warm up
			 * the cache here so that after we start a new transaction, the entries
			 * will already be in the hash table, hence we won't be holding any snapshots.
			 */
			WarmUpConnParamsHash();
#endif

			/*
			 * Since it is not certain whether the code-path that we followed
			 * until reaching here caused grabbing any snapshots or not, we
			 * need to pop the active snapshot if we had any, to ensure not
			 * leaking any snapshots.
			 *
			 * For example, EnsureCoordinator might return without grabbing
			 * any snapshots if we didn't receive any invalidation messages
			 * but the otherwise is also possible.
			 */
			if (ActiveSnapshotSet())
			{
				PopActiveSnapshot();
			}

			CommitTransactionCommand(false);
			StartTransactionCommand();

#if UX_VERSION_NUM >= 140000

			/*
			 * Tell other backends to ignore us, even if we grab any
			 * snapshots via adaptive executor.
			 */
			set_indexsafe_procflags();

			/*
			 * We should not have any CREATE INDEX commands go through the
			 * local backend as we signaled other backends that this backend
			 * is executing a "safe" index command (PROC_IN_SAFE_IC), which
			 * is NOT true, we are only faking uxdb based on the reasoning
			 * given above.
			 */
			Assert(localExecutionSupported == false);
#endif
		}

		MemoryContext savedContext = CurrentMemoryContext;

		UX_TRY();
		{
			ExecuteUtilityTaskList(ddlJob->taskList, localExecutionSupported);

			if (shouldSyncMetadata)
			{
				List *commandList = list_make1(DISABLE_DDL_PROPAGATION);

				char *currentSearchPath = CurrentSearchPath();

				/*
				 * Given that we're relaying the query to the worker nodes directly,
				 * we should set the search path exactly the same when necessary.
				 */
				if (currentSearchPath != NULL)
				{
					commandList = lappend(commandList,
										  psprintf("SET search_path TO %s;",
												   currentSearchPath));
				}

				commandList = lappend(commandList, (char *) ddlJob->metadataSyncCommand);

				SendBareCommandListToMetadataWorkers(commandList);
			}
		}
		UX_CATCH();
		{
			/* CopyErrorData() requires (CurrentMemoryContext != ErrorContext) */
			MemoryContextSwitchTo(savedContext);
			ErrorData *edata = CopyErrorData();

			/*
			 * In concurrent index creation, if a worker index with the same name already
			 * exists, prompt to DROP the current index and retry the original command
			 */
			if (edata->sqlerrcode == ERRCODE_DUPLICATE_TABLE)
			{
				ereport(ERROR,
						(errmsg("CONCURRENTLY-enabled index command failed"),
						 errdetail(
							 "CONCURRENTLY-enabled index commands can fail partially, "
							 "leaving behind an INVALID index."),
						 errhint("Use DROP INDEX CONCURRENTLY IF EXISTS to remove the "
								 "invalid index, then retry the original command.")));
			}
			else
			{
				ereport(WARNING,
						(errmsg(
							 "CONCURRENTLY-enabled index commands can fail partially, "
							 "leaving behind an INVALID index.\n Use DROP INDEX "
							 "CONCURRENTLY IF EXISTS to remove the invalid index.")));
				UX_RE_THROW();
			}
		}
		UX_END_TRY();
	}
}


#if UX_VERSION_NUM >= 140000

/*
 * set_indexsafe_procflags sets PROC_IN_SAFE_IC flag in MyProc->statusFlags.
 *
 * The flag is reset automatically at transaction end, so it must be set
 * for each transaction.
 *
 * Copied from ux/src/backend/commands/indexcmds.c
 * Also see ux commit c98763bf51bf610b3ee7e209fc76c3ff9a6b3163.
 */
static void
set_indexsafe_procflags(void)
{
	Assert(MyProc->xid == InvalidTransactionId &&
		   MyProc->xmin == InvalidTransactionId);

	LWLockAcquire(ProcArrayLock, LW_EXCLUSIVE);
	MyProc->statusFlags |= PROC_IN_SAFE_IC;
	ProcGlobal->statusFlags[MyProc->uxxactoff] = MyProc->statusFlags;
	LWLockRelease(ProcArrayLock);
}


#endif


/*
 * CurrentSearchPath is a C interface for calling current_schemas(bool) that
 * UXsinoDB exports.
 *
 * CurrentSchemas returns all the schemas in the seach_path that are seperated
 * with comma (,) sign. The returned string can be used to set the search_path.
 *
 * The function omits implicit schemas.
 *
 * The function returns NULL if there are no valid schemas in the search_path,
 * mimicing current_schemas(false) function.
 */
static char *
CurrentSearchPath(void)
{
	StringInfo currentSearchPath = makeStringInfo();
	List *searchPathList = fetch_search_path(false);
	bool schemaAdded = false;

	Oid searchPathOid = InvalidOid;
	foreach_oid(searchPathOid, searchPathList)
	{
		char *schemaName = get_namespace_name(searchPathOid);

		/* watch out for deleted namespace */
		if (schemaName)
		{
			if (schemaAdded)
			{
				appendStringInfoString(currentSearchPath, ",");
				schemaAdded = false;
			}

			appendStringInfoString(currentSearchPath, quote_identifier(schemaName));
			schemaAdded = true;
		}
	}

	/* fetch_search_path() returns a palloc'd list that we should free now */
	list_free(searchPathList);

	return (currentSearchPath->len > 0 ? currentSearchPath->data : NULL);
}


/*
 * IncrementUtilityHookCountersIfNecessary increments activeAlterTables and
 * activeDropSchemaOrDBs counters if utility command being processed implies
 * to do so.
 */
static void
IncrementUtilityHookCountersIfNecessary(Node *parsetree)
{
	if (IsA(parsetree, AlterTableStmt))
	{
		activeAlterTables++;
	}

	if (IsDropSchemaOrDB(parsetree))
	{
		activeDropSchemaOrDBs++;
	}
}


/*
 * PostStandardProcessUtility performs operations to alter (backend) global
 * state of uxmpp utility hook. Those operations should be done after standard
 * process utility executes even if it errors out.
 */
static void
PostStandardProcessUtility(Node *parsetree)
{
	DecrementUtilityHookCountersIfNecessary(parsetree);

	/*
	 * Re-forming the foreign key graph relies on the command being executed
	 * on the local table first. However, in order to decide whether the
	 * command leads to an invalidation, we need to check before the command
	 * is being executed since we read ux_constraint table. Thus, we maintain a
	 * local flag and do the invalidation after multi_ProcessUtility,
	 * before ExecuteDistributedDDLJob().
	 */
	InvalidateForeignKeyGraphForDDL();
}


/*
 * DecrementUtilityHookCountersIfNecessary decrements activeAlterTables and
 * activeDropSchemaOrDBs counters if utility command being processed implies
 * to do so.
 */
static void
DecrementUtilityHookCountersIfNecessary(Node *parsetree)
{
	if (IsA(parsetree, AlterTableStmt))
	{
		activeAlterTables--;
	}

	if (IsDropSchemaOrDB(parsetree))
	{
		activeDropSchemaOrDBs--;
	}
}


/*
 * MarkInvalidateForeignKeyGraph marks whether the foreign key graph should be
 * invalidated due to a DDL.
 */
void
MarkInvalidateForeignKeyGraph()
{
	shouldInvalidateForeignKeyGraph = true;
}


/*
 * InvalidateForeignKeyGraphForDDL simply keeps track of whether
 * the foreign key graph should be invalidated due to a DDL.
 */
void
InvalidateForeignKeyGraphForDDL(void)
{
	if (shouldInvalidateForeignKeyGraph)
	{
		InvalidateForeignKeyGraph();

		shouldInvalidateForeignKeyGraph = false;
	}
}


/*
 * DDLTaskList builds a list of tasks to execute a DDL command on a
 * given list of shards.
 */
List *
DDLTaskList(Oid relationId, const char *commandString)
{
	List *taskList = NIL;
	List *shardIntervalList = LoadShardIntervalList(relationId);
	Oid schemaId = get_rel_namespace(relationId);
	char *schemaName = get_namespace_name(schemaId);
	char *escapedSchemaName = quote_literal_cstr(schemaName);
	char *escapedCommandString = quote_literal_cstr(commandString);
	uint64 jobId = INVALID_JOB_ID;
	int taskId = 1;

	/* lock metadata before getting placement lists */
	LockShardListMetadata(shardIntervalList, ShareLock);

	ShardInterval *shardInterval = NULL;
	foreach_ptr(shardInterval, shardIntervalList)
	{
		uint64 shardId = shardInterval->shardId;
		StringInfo applyCommand = makeStringInfo();

		/*
		 * If rightRelationId is not InvalidOid, instead of worker_apply_shard_ddl_command
		 * we use worker_apply_inter_shard_ddl_command.
		 */
		appendStringInfo(applyCommand, WORKER_APPLY_SHARD_DDL_COMMAND, shardId,
						 escapedSchemaName, escapedCommandString);

		Task *task = UXmppMakeNode(Task);
		task->jobId = jobId;
		task->taskId = taskId++;
		task->taskType = DDL_TASK;
		SetTaskQueryString(task, applyCommand->data);
		task->replicationModel = REPLICATION_MODEL_INVALID;
		task->dependentTaskList = NULL;
		task->anchorShardId = shardId;
		task->taskPlacementList = ActiveShardPlacementList(shardId);

		taskList = lappend(taskList, task);
	}

	return taskList;
}


/*
 * NodeDDLTaskList builds a list of tasks to execute a DDL command on a
 * given target set of nodes.
 */
List *
NodeDDLTaskList(TargetWorkerSet targets, List *commands)
{
	/* don't allow concurrent node list changes that require an exclusive lock */
	List *workerNodes = TargetWorkerSetNodeList(targets, RowShareLock);

	if (list_length(workerNodes) <= 0)
	{
		/*
		 * if there are no nodes we don't have to plan any ddl tasks. Planning them would
		 * cause the executor to stop responding.
		 */
		return NIL;
	}

	Task *task = UXmppMakeNode(Task);
	task->taskType = DDL_TASK;
	SetTaskQueryStringList(task, commands);

	WorkerNode *workerNode = NULL;
	foreach_ptr(workerNode, workerNodes)
	{
		ShardPlacement *targetPlacement = UXmppMakeNode(ShardPlacement);
		targetPlacement->nodeName = workerNode->workerName;
		targetPlacement->nodePort = workerNode->workerPort;
		targetPlacement->groupId = workerNode->groupId;

		task->taskPlacementList = lappend(task->taskPlacementList, targetPlacement);
	}

	DDLJob *ddlJob = palloc0(sizeof(DDLJob));
	ddlJob->targetObjectAddress = InvalidObjectAddress;
	ddlJob->metadataSyncCommand = NULL;
	ddlJob->taskList = list_make1(task);
	return list_make1(ddlJob);
}


/*
 * AlterTableInProgress returns true if we're processing an ALTER TABLE command
 * right now.
 */
bool
AlterTableInProgress(void)
{
	return activeAlterTables > 0;
}


/*
 * DropSchemaOrDBInProgress returns true if we're processing a DROP SCHEMA
 * or a DROP DATABASE command right now.
 */
bool
DropSchemaOrDBInProgress(void)
{
	return activeDropSchemaOrDBs > 0;
}
