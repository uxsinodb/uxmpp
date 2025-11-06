/*-------------------------------------------------------------------------
 *
 * log_utils.c
 *	  Utilities regarding logs
 *
 * Copyright (c) UXmpp Data, Inc.
 *-------------------------------------------------------------------------
 */

#include "uxdb.h"

#include "distributed/ux_version_constants.h"

#include "utils/guc.h"
#include "distributed/log_utils.h"
#include "distributed/errormessage.h"
#include "common/sha2.h"

#include "utils/builtins.h"

#if UX_VERSION_NUM >= UX_VERSION_14
#include "common/cryptohash.h"
#endif


/*
 * GUC controls showing of some of the unwanted uxmpp messages, it is intended to be set false
 * before vanilla tests to not break uxdb test logs.
 */
bool EnableUnsupportedFeatureMessages = true;

/*
 * IsLoggableLevel returns true if either of client or server log guc is configured to
 * log the given log level.
 * In uxdb, log can be configured differently for clients and servers.
 */
bool
IsLoggableLevel(int logLevel)
{
	return log_min_messages <= logLevel || client_min_messages <= logLevel;
}
