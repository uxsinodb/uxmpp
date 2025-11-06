/*-------------------------------------------------------------------------
 *
 * uxmpp_depended_object.h
 *   Exposes functions related to hiding uxmpp depended objects while executing
 *   uxdb vanilla tests.
 *
 * Copyright (c) UXmppDependent Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#ifndef UXMPP_DEPENDED_OBJECT_H
#define UXMPP_DEPENDED_OBJECT_H

#include "nodes/nodes.h"
#include "nodes/parsenodes.h"
#include "distributed/commands.h"

extern bool HideUXmppDependentObjects;

/* DistOpsValidationState to be used to determine validity of dist ops */
typedef enum DistOpsValidationState
{
	HasAtLeastOneValidObject,
	HasNoneValidObject,
	HasObjectWithInvalidOwnership,
	NoAddressResolutionRequired
} DistOpsValidationState;

extern void SetLocalClientMinMessagesIfRunningUXTests(int
													  clientMinMessageLevel);
extern void SetLocalHideUXmppDependentObjectsDisabledWhenAlreadyEnabled(void);
extern bool HideUXmppDependentObjectsOnQueriesOfUxMetaTables(Node *node, void *context);
extern bool IsUxLocksTable(RangeTblEntry *rte);
extern DistOpsValidationState DistOpsValidityState(Node *node, const
												   DistributeObjectOps *ops);
extern bool DistOpsInValidState(DistOpsValidationState distOpsValidationState);

#endif /* UXMPP_DEPENDED_OBJECT_H */
