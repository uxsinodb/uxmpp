/*-------------------------------------------------------------------------
 *
 * array_type.h
 *	  Utility functions for dealing with array types.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#ifndef UXMPP_ARRAY_TYPE_H
#define UXMPP_ARRAY_TYPE_H

#include "uxdb.h"

#include "utils/array.h"


extern Datum * DeconstructArrayObject(ArrayType *arrayObject);
extern int32 ArrayObjectCount(ArrayType *arrayObject);
extern ArrayType * DatumArrayToArrayType(Datum *datumArray, int datumCount,
										 Oid datumTypeId);
extern List * IntegerArrayTypeToList(ArrayType *arrayObject);
extern List * TextArrayTypeToIntegerList(ArrayType *arrayObject);

#endif   /* UXMPP_ARRAY_TYPE_H */
