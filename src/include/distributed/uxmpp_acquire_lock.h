/*-------------------------------------------------------------------------
 *
 * uxmpp_acquire_lock.h
 *	  Background worker to help with acquiering locks by canceling competing backends.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#ifndef UXMPP_ACQUIRE_LOCK_H
#define UXMPP_ACQUIRE_LOCK_H


#include "uxmaster/bgworker.h"

BackgroundWorkerHandle * StartLockAcquireHelperBackgroundWorker(int backendToHelp,
																int32 lock_cooldown);

#endif /* UXMPP_ACQUIRE_LOCK_H */
