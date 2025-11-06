/*-------------------------------------------------------------------------
 *
 * uxmpp_nodes.h
 *	  Additional node types, and related infrastructure, for UXmpp.
 *
 * To add a new node type to UXmpp, perform the following:
 *
 *   * Add a new UXmppNodeTag value to use as a tag for the node. Add
 *     the node's name at a corresponding offset within the array named
 *     UXmppNodeTagNamesD at the top of uxmpp_nodefuncs.c
 *
 *   * Describe the node in a struct, which must have a UXmppNode as
 *     its first element
 *
 *   * Implement an 'outfunc' for the node in uxmpp_outfuncs.c, using
 *     the macros defined within that file. This function will handle
 *     converting the node to a string
 *
 *   * Implement a 'readfunc' for the node in uxmpp_readfuncs.c, using
 *     the macros defined within that file. This function will handle
 *     converting strings into instances of the node
 *
 *   * Use DEFINE_NODE_METHODS within the nodeMethods array (near the
 *     bottom of uxmpp_nodefuncs.c) to register the node in UXsinoDB
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#ifndef UXMPP_NODES_H
#define UXMPP_NODES_H

#include "nodes/extensible.h"

/*
 * UXmpp Node Tags
 *
 * These have to be distinct from the ideas used in uxdb' nodes.h
 *
 * NOTE: This list must match UXmppNodeTagNamesD from uxmpp_nodefuncs.c
 */
#define UXMPP_NODE_TAG_START	1200
typedef enum UXmppNodeTag
{
	T_MultiNode = UXMPP_NODE_TAG_START, /* FIXME: perhaps use something less predicable? */
	T_MultiTreeRoot,
	T_MultiProject,
	T_MultiCollect,
	T_MultiSelect,
	T_MultiTable,
	T_MultiJoin,
	T_MultiPartition,
	T_MultiCartesianProduct,
	T_MultiExtendedOp,
	T_Job,
	T_MapMergeJob,
	T_DistributedPlan,
	T_DistributedSubPlan,
	T_UsedDistributedSubPlan,
	T_Task,
	T_LocalPlannedStatement,
	T_ShardInterval,
	T_ShardPlacement,
	T_RelationShard,
	T_RelationRowLock,
	T_DeferredErrorMessage,
	T_GroupShardPlacement,
	T_TableDDLCommand
} UXmppNodeTag;


extern const char** UXmppNodeTagNames;


typedef struct UXmppNode
{
	ExtensibleNode extensible;
	UXmppNodeTag uxmpp_tag; /* for quick type determination */
} UXmppNode;

#define UXmppNodeTag(nodeptr)		UXmppNodeTagI((Node*) nodeptr)

static inline int
UXmppNodeTagI(Node *node)
{
	if (!IsA(node, ExtensibleNode))
	{
		return nodeTag(node);
	}

	return ((UXmppNode*)(node))->uxmpp_tag;
}

/*
 * Uxdb's nodes/nodes.h has more information on why we do this.
 */
#ifdef __GNUC__

/* UXmpp variant of newNode(), don't use directly. */
#define UXmppNewNode(size, tag) \
({	UXmppNode   *_result; \
	AssertMacro((size) >= sizeof(UXmppNode));		/* need the tag, at least */ \
	_result = (UXmppNode *) palloc0fast(size); \
	_result->extensible.type = T_ExtensibleNode; \
	_result->extensible.extnodename = UXmppNodeTagNames[tag - UXMPP_NODE_TAG_START]; \
	_result->uxmpp_tag =(int) (tag); \
	_result; \
})

#else

extern UXmppNode *newUXmppNodeMacroHolder;

#define UXmppNewNode(size, tag) \
( \
	AssertMacro((size) >= sizeof(UXmppNode)),		/* need the tag, at least */ \
	newUXmppNodeMacroHolder = (UXmppNode *) palloc0fast(size), \
	newUXmppNodeMacroHolder->extensible.type = T_ExtensibleNode, \
	newUXmppNodeMacroHolder->extensible.extnodename = UXmppNodeTagNames[tag - UXMPP_NODE_TAG_START], \
	newUXmppNodeMacroHolder->uxmpp_tag =(int) (tag), \
	newUXmppNodeMacroHolder \
)

#endif


/*
 * IsA equivalent that compares node tags, including UXmpp-specific nodes.
 */
#define UXmppIsA(nodeptr,_type_)	(UXmppNodeTag(nodeptr) == T_##_type_)


/*
 * UXmppMakeNode is UXmpp variant of makeNode(). Use it to create nodes of
 * the types listed in the UXmppNodeTag enum and plain NodeTag. Initializes
 * memory, besides the node tag, to 0.
 */
#define UXmppMakeNode(_type_) ((_type_ *) UXmppNewNode(sizeof(_type_),T_##_type_))


#endif /* UXMPP_NODES_H */
