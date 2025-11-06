/*-------------------------------------------------------------------------
 *
 * uxmpp_readfuncs.c
 *    UXmpp specific node functions
 *
 * Portions Copyright (c) 1996-2014, UXsinoDB Global Development Group
 * Portions Copyright (c) 1994, Regents of the University of California
 * Portions Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */
#include "uxdb.h"

#include "distributed/uxmpp_nodefuncs.h"

void
ReadUnsupportedUXmppNode(READFUNC_ARGS)
{
	ereport(ERROR, (errmsg("not implemented")));
}
