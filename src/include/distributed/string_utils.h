/*-------------------------------------------------------------------------
 *
 * string_utils.h
 *   Utilities related to strings.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#ifndef UXMPP_STRING_UTILS_H
#define UXMPP_STRING_UTILS_H

#include "uxdb.h"

extern char * ConvertIntToString(int val);

#define StringStartsWith(str, prefix) \
	(strncmp(str, prefix, strlen(prefix)) == 0)

#endif /* UXMPP_STRING_UTILS_H */
