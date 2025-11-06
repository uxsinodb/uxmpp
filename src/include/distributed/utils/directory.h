/*-------------------------------------------------------------------------
 *
 * directory.h
 *	  Utility functions for dealing with directories.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#ifndef UXMPP_DIRECTORY_H
#define UXMPP_DIRECTORY_H

#include "uxdb.h"
#include "lib/stringinfo.h"


#define UX_JOB_CACHE_DIR "uxsql_job_cache"


extern void CleanupJobCacheDirectory(void);
extern void UXmppCreateDirectory(StringInfo directoryName);
extern void UXmppRemoveDirectory(const char *filename);


#endif   /* UXMPP_DIRECTORY_H */
