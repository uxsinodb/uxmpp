/*-------------------------------------------------------------------------
 *
 * tuplestore.h
 *	  Utilities regarding calls to UX functions
 *
 * Copyright (c) UXmpp Data, Inc.
 *-------------------------------------------------------------------------
 */


#ifndef UXMPP_TUPLESTORE_H
#define UXMPP_TUPLESTORE_H
#include "funcapi.h"

/* Function declaration for getting oid for the given function name */
extern
ReturnSetInfo * CheckTuplestoreReturn(FunctionCallInfo fcinfo, TupleDesc *tupdesc);

extern
Tuplestorestate * SetupTuplestore(FunctionCallInfo fcinfo, TupleDesc *tupdesc);
#endif
