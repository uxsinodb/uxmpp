/*-------------------------------------------------------------------------
 *
 * string_utils.c
 *
 * This file contains functions to perform useful operations on strings.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#include "uxdb.h"

#include "distributed/relay_utility.h"
#include "distributed/string_utils.h"

/*
 * ConvertIntToString returns the string version of given integer.
 */
char *
ConvertIntToString(int val)
{
	StringInfo str = makeStringInfo();

	appendStringInfo(str, "%d", val);

	return str->data;
}
