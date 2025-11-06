/*-------------------------------------------------------------------------
 *
 * enterprise.h
 *
 * Utilities related to enterprise code in the community version.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#ifndef UXMPP_ENTERPRISE_H
#define UXMPP_ENTERPRISE_H

#include "uxdb.h"
#include "fmgr.h"

/*Begin added by jinshengqiang for #154788 at 2022/08/19 reviewer:huyuanni */
#define NOT_SUPPORTED_IN_COMMUNITY(name) \
	UX_FUNCTION_INFO_V1(name); \
	Datum name(UX_FUNCTION_ARGS) { \
		ereport(ERROR, (errcode(ERRCODE_FEATURE_NOT_SUPPORTED), \
						errmsg(# name "() is only supported on current version"))); \
	}
/*End added by jinshengqiang for #154788 at 2022/08/19 reviewer:huyuanni */
#endif
