/*-------------------------------------------------------------------------
 *
 * sequence.h
 *	  Functions for dealing with sequences
 *
 * Copyright (c) UXmpp Data, Inc.
 *-------------------------------------------------------------------------
 */

#ifndef UXMPP_SEQUENCE_H
#define UXMPP_SEQUENCE_H

#include "access/attnum.h"
#include "nodes/ux_list.h"


extern bool ColumnDefaultsToNextVal(Oid relationId, AttrNumber attrNumber);
extern void ExtractDefaultColumnsAndOwnedSequences(Oid relationId,
												   List **columnNameList,
												   List **ownedSequenceIdList);

extern bool SkipRowIdSequence(Oid relationId, Oid sequenceOid);
#endif /* UXMPP_SEQUENCE_H */
