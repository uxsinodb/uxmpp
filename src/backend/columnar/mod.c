/*-------------------------------------------------------------------------
 *
 * mod.c
 *
 * This file contains module-level definitions.
 *
 * Portions Copyright (c) 2016-2023, Beijing Uxsino Software Limited, Co.
 * Copyright (c) 2016, UXmpp Data, Inc.
 *
 * $Id$
 *
 *-------------------------------------------------------------------------
 */

#include "uxdb.h"

#include "fmgr.h"

#include "uxmpp_version.h"

#include "columnar/columnar.h"
#include "columnar/columnar_tableam.h"


UX_MODULE_MAGIC;

void _UX_init(void);

void
_UX_init(void)
{
	columnar_init();
}
