/*
 * uxmpp_depended_object.c
 *
 * Implements exposed functions related to hiding uxmpp depended objects.
 *
 * Copyright (c) UXmpp Data, Inc.
 */

#include "uxdb.h"
#include "miscadmin.h"

#include "catalog/namespace.h"
#include "catalog/ux_aggregate.h"
#include "catalog/ux_am.h"
#include "catalog/ux_amop.h"
#include "catalog/ux_amproc.h"
#include "catalog/ux_attribute.h"
#include "catalog/ux_attrdef.h"
#include "catalog/ux_constraint.h"
#include "catalog/ux_class.h"
#include "catalog/ux_depend.h"
#include "catalog/ux_enum.h"
#include "catalog/ux_event_trigger.h"
#include "catalog/ux_language.h"
#include "catalog/ux_namespace.h"
#include "catalog/ux_operator.h"
#include "catalog/ux_opclass.h"
#include "catalog/ux_opfamily.h"
#include "catalog/ux_proc.h"
#include "catalog/ux_rewrite.h"
#include "catalog/ux_sequence.h"
#include "catalog/ux_statistic.h"
#include "catalog/ux_trigger.h"
#include "catalog/ux_ts_config.h"
#include "catalog/ux_ts_dict.h"
#include "catalog/ux_ts_template.h"
#include "catalog/ux_type.h"
#include "distributed/metadata_cache.h"
#include "distributed/commands.h"
#include "distributed/listutils.h"
#include "distributed/log_utils.h"
#include "distributed/shared_library_init.h"
#include "distributed/uxmpp_depended_object.h"
#include "nodes/makefuncs.h"
#include "nodes/nodeFuncs.h"
#include "nodes/parsenodes.h"
#include "parser/parse_type.h"
#include "storage/large_object.h"
#include "utils/lsyscache.h"
#include "utils/syscache.h"

/*
 * GUC hides any objects, which depends on uxmpp extension, from ux meta class queries,
 * it is intended to be used in vanilla tests to not break uxdb test logs
 */
bool HideUXmppDependentObjects = false;

static Node * CreateUXmppDependentObjectExpr(int uxMetaTableVarno, int uxMetaTableOid);
static List * GetUXmppDependedObjectArgs(int uxMetaTableVarno, int uxMetaTableOid);
static bool AlterRoleSetStatementContainsAll(Node *node);
static bool HasDropCommandViolatesOwnership(Node *node);
static bool AnyObjectViolatesOwnership(DropStmt *dropStmt);

/*
 * IsUxLocksTable returns true if RTE is ux_locks table.
 */
bool
IsUxLocksTable(RangeTblEntry *rte)
{
	Oid uxLocksId = get_relname_relid(compatible_backend ? "UX_LOCKS" : "ux_locks", get_namespace_oid( compatible_backend ? "UX_CATALOG" : "ux_catalog", false));
	return rte->relid == uxLocksId;
}


/*
 * SetLocalHideUXmppDependentObjectsDisabledWhenAlreadyEnabled disables the GUC HideUXmppDependentObjects
 * if only it is enabled for local transaction.
 */
void
SetLocalHideUXmppDependentObjectsDisabledWhenAlreadyEnabled(void)
{
	if (!HideUXmppDependentObjects)
	{
		return;
	}

	set_config_option("uxmpp.hide_uxmpp_dependent_objects", "false",
					  (superuser() ? UXC_SUSET : UXC_USERSET), UXC_S_SESSION,
					  GUC_ACTION_LOCAL, true, 0, false);
}


/*
 * SetLocalClientMinMessagesIfRunningUXTests sets client_min_message locally to the given value
 * if EnableUnsupportedFeatureMessages is set to false.
 */
void
SetLocalClientMinMessagesIfRunningUXTests(int clientMinMessageLevel)
{
	if (EnableUnsupportedFeatureMessages)
	{
		return;
	}

	const char *clientMinMessageLevelName = GetClientMinMessageLevelNameForValue(
		clientMinMessageLevel);

	set_config_option("client_min_messages", clientMinMessageLevelName,
					  (superuser() ? UXC_SUSET : UXC_USERSET), UXC_S_SESSION,
					  GUC_ACTION_LOCAL, true, 0, false);
}


/*
 * HideUXmppDependentObjectsOnQueriesOfUxMetaTables adds a NOT is_uxmpp_depended_object(oid, oid) expr
 * to the quals of meta class RTEs that we are interested in.
 */
bool
HideUXmppDependentObjectsOnQueriesOfUxMetaTables(Node *node, void *context)
{
	if (!UXmppHasBeenLoaded() || !HideUXmppDependentObjects || node == NULL)
	{
		return false;
	}

	if (IsA(node, Query))
	{
		Query *query = (Query *) node;
		MemoryContext queryContext = GetMemoryChunkContext(query);

		/*
		 * We process the whole rtable rather than visiting individual RangeTblEntry's
		 * in the walker, since we need to know the varno to generate the right
		 * filter.
		 */
		int varno = 0;
		RangeTblEntry *rangeTableEntry = NULL;

		foreach_ptr(rangeTableEntry, query->rtable)
		{
			varno++;

			if (rangeTableEntry->rtekind == RTE_RELATION)
			{
				/* make sure the expression is in the right memory context */
				MemoryContext originalContext = MemoryContextSwitchTo(queryContext);

				Oid metaTableOid = InvalidOid;

				/*
				 * add NOT is_uxmpp_depended_object(oid, oid) to the quals
				 * of the RTE if it is a ux meta table that we are interested in.
				 */
				switch (rangeTableEntry->relid)
				{
					/* ux_class */
					case RelationRelationId:

					/* ux_proc */
					case ProcedureRelationId:

					/* ux_am */
					case AccessMethodRelationId:

					/* ux_type */
					case TypeRelationId:

					/* ux_enum */
					case EnumRelationId:

					/* ux_event_trigger */
					case EventTriggerRelationId:

					/* ux_trigger */
					case TriggerRelationId:

					/* ux_rewrite */
					case RewriteRelationId:

					/* ux_attrdef */
					case AttrDefaultRelationId:

					/* ux_constraint */
					case ConstraintRelationId:

					/* ux_ts_config */
					case TSConfigRelationId:

					/* ux_ts_template */
					case TSTemplateRelationId:

					/* ux_ts_dict */
					case TSDictionaryRelationId:

					/* ux_language */
					case LanguageRelationId:

					/* ux_namespace */
					case NamespaceRelationId:

					/* ux_sequence */
					case SequenceRelationId:

					/* ux_statistic */
					case StatisticRelationId:

					/* ux_attribute */
					case AttributeRelationId:

					/* ux_index */
					case IndexRelationId:

					/* ux_operator */
					case OperatorRelationId:

					/* ux_opclass */
					case OperatorClassRelationId:

					/* ux_opfamily */
					case OperatorFamilyRelationId:

					/* ux_amop */
					case AccessMethodOperatorRelationId:

					/* ux_amproc */
					case AccessMethodProcedureRelationId:

					/* ux_aggregate */
					case AggregateRelationId:
					{
						metaTableOid = rangeTableEntry->relid;
						break;
					}

					default:
					{
						metaTableOid = InvalidOid;
						break;
					}
				}

				if (OidIsValid(metaTableOid))
				{
					/*
					 * We found a valid ux meta class in query,
					 * so we assert below conditions.
					 */
					Assert(query->jointree != NULL);
					Assert(query->jointree->fromlist != NULL);

					Node *uxmppDependentObjExpr =
						CreateUXmppDependentObjectExpr(varno, metaTableOid);

					/*
					 * We do not use security quals because a uxdb vanilla test fails
					 * with a change of order for its result.
					 */
					query->jointree->quals = make_and_qual(
						query->jointree->quals, uxmppDependentObjExpr);
				}

				MemoryContextSwitchTo(originalContext);
			}
		}

		return query_tree_walker((Query *) node,
								 HideUXmppDependentObjectsOnQueriesOfUxMetaTables,
								 context, 0);
	}

	return expression_tree_walker(node, HideUXmppDependentObjectsOnQueriesOfUxMetaTables,
								  context);
}


/*
 * CreateUXmppDependentObjectExpr constructs an expression of the form:
 * NOT ux_catalog.is_uxmpp_depended_object(oid, oid)
 */
static Node *
CreateUXmppDependentObjectExpr(int uxMetaTableVarno, int uxMetaTableOid)
{
	/* build the call to read_intermediate_result */
	FuncExpr *funcExpr = makeNode(FuncExpr);
	funcExpr->funcid = UXmppDependentObjectFuncId();
	funcExpr->funcretset = false;
	funcExpr->funcvariadic = false;
	funcExpr->funcformat = 0;
	funcExpr->funccollid = 0;
	funcExpr->inputcollid = 0;
	funcExpr->location = -1;
	funcExpr->args = GetUXmppDependedObjectArgs(uxMetaTableVarno, uxMetaTableOid);

	BoolExpr *notExpr = makeNode(BoolExpr);
	notExpr->boolop = NOT_EXPR;
	notExpr->args = list_make1(funcExpr);
	notExpr->location = -1;

	return (Node *) notExpr;
}


/*
 * GetUXmppDependedObjectArgs returns func arguments for ux_catalog.is_uxmpp_depended_object
 */
static List *
GetUXmppDependedObjectArgs(int uxMetaTableVarno, int uxMetaTableOid)
{
	/*
	 * set attribute number for the oid, which we are insterest in, inside ux meta tables.
	 * We are accessing the 1. col(their own oid or their relation's oid) to get the related
	 * object's oid for all of the ux meta tables except ux_enum and ux_index. For ux_enum,
	 * class, we access its 2. col(its type's oid) to see if its type depends on uxmpp,
	 * so it does. For ux_index, we access its 2. col (its relation's oid) to see if its relation
	 * depends on uxmpp, so it does.
	 */
	AttrNumber oidAttNum = 1;
	if (uxMetaTableOid == EnumRelationId || uxMetaTableOid == IndexRelationId)
	{
		oidAttNum = 2;
	}

	/* create const for meta table oid */
	Const *metaTableOidConst = makeConst(OIDOID, -1, InvalidOid, sizeof(Oid),
										 ObjectIdGetDatum(uxMetaTableOid),
										 false, true);

	/*
	 * create a var for the oid that we are interested in,
	 * col type should be regproc for ux_aggregate table; else oid
	 */
	Oid varType = (uxMetaTableOid == AggregateRelationId) ? REGPROCOID : OIDOID;
	Var *oidVar = makeVar(uxMetaTableVarno, oidAttNum,
						  varType, -1, InvalidOid, 0);

	return list_make2((Node *) metaTableOidConst, (Node *) oidVar);
}


/*
 * DistOpsValidityState returns validation state for given dist ops.
 */
DistOpsValidationState
DistOpsValidityState(Node *node, const DistributeObjectOps *ops)
{
	if (ops && ops->operationType == DIST_OPS_CREATE)
	{
		/*
		 * We should not validate CREATE statements because no address exists
		 * here yet.
		 */
		return NoAddressResolutionRequired;
	}
	else if (AlterRoleSetStatementContainsAll(node))
	{
		/*
		 * We should not validate 'ALTER ROLE ALL [SET|UNSET] because for the role ALL
		 * AlterRoleSetStmtObjectAddress returns an invalid address even though it should not.
		 */
		return NoAddressResolutionRequired;
	}
	else if (HasDropCommandViolatesOwnership(node))
	{
		/*
		 * found object with an invalid ownership, UX will complain if there is any object
		 * with an invalid ownership.
		 */
		return HasObjectWithInvalidOwnership;
	}

	if (ops && ops->address)
	{
		bool missingOk = true;
		bool isPostprocess = false;
		List *objectAddresses = ops->address(node, missingOk, isPostprocess);
		ObjectAddress *objectAddress = NULL;
		foreach_ptr(objectAddress, objectAddresses)
		{
			if (OidIsValid(objectAddress->objectId))
			{
				/* found one valid object */
				return HasAtLeastOneValidObject;
			}
		}

		/* no valid objects */
		return HasNoneValidObject;
	}
	else
	{
		/* if the object doesn't have address defined, we donot validate */
		return NoAddressResolutionRequired;
	}
}


/*
 * DistOpsInValidState returns true if given state is valid to execute
 * preprocess and qualify steps.
 */
bool
DistOpsInValidState(DistOpsValidationState distOpsValidationState)
{
	return distOpsValidationState == HasAtLeastOneValidObject || distOpsValidationState ==
		   NoAddressResolutionRequired;
}


/*
 * AlterRoleSetStatementContainsAll returns true if the statement is a
 * ALTER ROLE ALL (SET / RESET).
 */
static bool
AlterRoleSetStatementContainsAll(Node *node)
{
	if (node == NULL)
	{
		return false;
	}

	if (nodeTag(node) == T_AlterRoleSetStmt)
	{
		/* rolespec is null for the role 'ALL' */
		AlterRoleSetStmt *alterRoleSetStmt = castNode(AlterRoleSetStmt, node);

		return alterRoleSetStmt->role == NULL;
	}

	return false;
}


/*
 * HasDropCommandViolatesOwnership returns true if any object in the given
 * statement violates object ownership.
 *
 * Currently there is only one test which fails due to object ownership.
 * The command that is failing is DROP. If in the future we hit other
 * commands like this, we should expand this function.
 */
static bool
HasDropCommandViolatesOwnership(Node *node)
{
	if (!IsA(node, DropStmt))
	{
		return false;
	}

	DropStmt *dropStmt = castNode(DropStmt, node);
	if (AnyObjectViolatesOwnership(dropStmt))
	{
		return true;
	}

	return false;
}


/*
 * AnyObjectViolatesOwnership return true if given object in stmt violates ownership.
 */
static bool
AnyObjectViolatesOwnership(DropStmt *dropStmt)
{
	volatile ObjectAddress objectAddress = { 0 };
	Relation relation = NULL;
	bool objectViolatesOwnership = false;
	ObjectType objectType = dropStmt->removeType;
	bool missingOk = dropStmt->missing_ok;

	Node *object = NULL;
	foreach_ptr(object, dropStmt->objects)
	{
		UX_TRY();
		{
			objectAddress = get_object_address(objectType, object,
											   &relation, AccessShareLock, missingOk);


			if (OidIsValid(objectAddress.objectId))
			{
				/*
				 * if object violates ownership, check_object_ownership will throw error.
				 */
				check_object_ownership(GetUserId(),
									   objectType,
									   objectAddress,
									   object, relation);
			}
		}
		UX_CATCH();
		{
			if (OidIsValid(objectAddress.objectId))
			{
				/* ownership violation */
				objectViolatesOwnership = true;
			}
		}
		UX_END_TRY();

		if (relation != NULL)
		{
			relation_close(relation, AccessShareLock);
			relation = NULL;
		}

		/* we found ownership violation, so can return here */
		if (objectViolatesOwnership)
		{
			return true;
		}
	}

	return false;
}
