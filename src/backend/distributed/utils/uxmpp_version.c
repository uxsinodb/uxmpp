/*-------------------------------------------------------------------------
 *
 * uxmpp_version.c
 *
 * This file contains functions for displaying the UXmpp version string
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#include "uxdb.h"

#include "uxmpp_version.h"
#include "utils/builtins.h"


/* exports for SQL callable functions */
UX_FUNCTION_INFO_V1(uxmpp_version);

/* GIT_VERSION is passed in as a compiler flag during builds that have git installed */
#ifdef GIT_VERSION
#define GIT_REF " gitref: " GIT_VERSION
#else
#define GIT_REF
#endif

Datum
uxmpp_version(UX_FUNCTION_ARGS)
{
	UX_RETURN_TEXT_P(cstring_to_text(UXMPP_VERSION_STR GIT_REF));
}
