/*-------------------------------------------------------------------------
 *
 * function_utils.h
 *	  Utilities regarding calls to UX functions
 *
 * Copyright (c) UXmpp Data, Inc.
 *-------------------------------------------------------------------------
 */

#ifndef UXMPP_FUNCTION_UTILS_H
#define UXMPP_FUNCTION_UTILS_H

#include "uxdb.h"

#include "nodes/execnodes.h"


/* Function declaration for getting oid for the given function name */
extern Oid FunctionOid(const char *schemaName, const char *functionName,
					   int argumentCount);
extern Oid FunctionOidExtended(const char *schemaName, const char *functionName, int
							   argumentCount, bool missingOK);
extern ReturnSetInfo * FunctionCallGetTupleStore1(UXFunction function, Oid functionId,
												  Datum argument);

#endif /* UXMPP_FUNCTION_UTILS_H */
