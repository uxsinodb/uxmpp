/*-------------------------------------------------------------------------
 *
 * function.h
 *	  Utility functions for dealing with functions.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#ifndef UXMPP_FUNCTION_H
#define UXMPP_FUNCTION_H

#include "uxdb.h"
#include "fmgr.h"


extern FmgrInfo * GetFunctionInfo(Oid typeId, Oid accessMethodId, int16 procedureId);


#endif   /* UXMPP_FUNCTION_H */
