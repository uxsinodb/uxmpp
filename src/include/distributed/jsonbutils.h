/*-------------------------------------------------------------------------
 *
 * jsonbutils.h
 *
 * Declarations for public utility functions related to jsonb.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */
#ifndef UXMPP_JSONBUTILS_H
#define UXMPP_JSONBUTILS_H

#include "uxdb.h"

bool ExtractFieldJsonbDatum(Datum jsonbDoc, const char *fieldName, Datum *result);
text * ExtractFieldTextP(Datum jsonbDoc, const char *fieldName);
bool ExtractFieldBoolean(Datum jsonbDoc, const char *fieldName, bool defaultValue);

#endif /* UXMPP_JSONBUTILS_H */
