/*
 * uxmpp_depended_object.c
 *
 * Implements udf function related to hiding uxmpp depended objects while executing
 * uxdb vanilla tests.
 *
 * Copyright (c) UXmpp Data, Inc.
 */

#include "uxdb.h"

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
#include "distributed/uxmpp_depended_object.h"
#include "distributed/listutils.h"
#include "distributed/metadata_cache.h"
#include "distributed/metadata/dependency.h"
#include "distributed/metadata/distobject.h"

static bool IsUXmppDependentObject(ObjectAddress objectAddress);

UX_FUNCTION_INFO_V1(is_uxmpp_depended_object);

/*
 * is_uxmpp_depended_object a wrapper around IsUXmppDependentObject, so
 * see the details there.
 *
 * The first parameter expects an oid for
 * a ux meta class, and the second parameter expects an oid for
 * the object which is found in the ux meta class.
 */
Datum
is_uxmpp_depended_object(UX_FUNCTION_ARGS)
{
	CheckUXmppVersion(ERROR);

	if (UX_ARGISNULL(0) || UX_ARGISNULL(1))
	{
		/* Because we want to return false for null arguments, we donot use strict keyword while creating that function. */
		UX_RETURN_BOOL(false);
	}

	Oid metaTableId = UX_GETARG_OID(0);
	Oid objectId = UX_GETARG_OID(1);

	if (!OidIsValid(metaTableId) || !OidIsValid(objectId))
	{
		/* we cannot continue without valid meta table or object oid */
		UX_RETURN_BOOL(false);
	}

	bool dependsOnUXmpp = false;

	ObjectAddress objectAdress = { metaTableId, objectId, 0 };

	switch (metaTableId)
	{
		case ProcedureRelationId:
		case AccessMethodRelationId:
		case EventTriggerRelationId:
		case TriggerRelationId:
		case OperatorRelationId:
		case OperatorClassRelationId:
		case OperatorFamilyRelationId:
		case AccessMethodOperatorRelationId:
		case AccessMethodProcedureRelationId:
		case TSConfigRelationId:
		case TSTemplateRelationId:
		case TSDictionaryRelationId:
		case LanguageRelationId:
		case RewriteRelationId:
		case AttrDefaultRelationId:
		case NamespaceRelationId:
		case ConstraintRelationId:
		case TypeRelationId:
		case RelationRelationId:
		{
			/* meta classes that access their own oid */
			dependsOnUXmpp = IsUXmppDependentObject(objectAdress);
			break;
		}

		case EnumRelationId:
		{
			/*
			 * we do not directly access the oid in ux_enum,
			 * because it does not exist in ux_depend, but its type does
			 */
			objectAdress.classId = TypeRelationId;
			dependsOnUXmpp = IsUXmppDependentObject(objectAdress);
			break;
		}

		case IndexRelationId:
		case AttributeRelationId:
		case SequenceRelationId:
		case StatisticRelationId:
		{
			/* meta classes that access their relation's oid */
			objectAdress.classId = RelationRelationId;
			dependsOnUXmpp = IsUXmppDependentObject(objectAdress);
			break;
		}

		case AggregateRelationId:
		{
			/* We access procedure oid for aggregates. */
			objectAdress.classId = ProcedureRelationId;
			dependsOnUXmpp = IsUXmppDependentObject(objectAdress);
			break;
		}

		default:
		{
			break;
		}
	}

	UX_RETURN_BOOL(dependsOnUXmpp);
}


/*
 * IsUXmppDependentObject returns true if the given object depends on the uxmpp extension.
 */
static bool
IsUXmppDependentObject(ObjectAddress objectAddress)
{
	if (IsObjectAddressOwnedByUXmpp(&objectAddress))
	{
		/* object itself is owned by uxmpp */
		return true;
	}

	/* check if object's any dependency is owned by uxmpp. */
	List *uxmppDependencies = GetAllUXmppDependedDependenciesForObject(&objectAddress);
	return list_length(uxmppDependencies) > 0;
}
