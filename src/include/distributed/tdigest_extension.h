/*-------------------------------------------------------------------------
 *
 * tdigest_extension.c
 *    Helper functions to get access to tdigest specific data.
 *
 * Copyright (c) UXmpp Data, Inc.
 *-------------------------------------------------------------------------
 */

#ifndef UXMPP_TDIGEST_EXTENSION_H
#define UXMPP_TDIGEST_EXTENSION_H

/* tdigest related functions */
extern Oid TDigestExtensionSchema(void);
extern Oid TDigestExtensionTypeOid(void);
extern Oid TDigestExtensionAggTDigest1(void);
extern Oid TDigestExtensionAggTDigest2(void);
extern Oid TDigestExtensionAggTDigestPercentile2(void);
extern Oid TDigestExtensionAggTDigestPercentile2a(void);
extern Oid TDigestExtensionAggTDigestPercentile3(void);
extern Oid TDigestExtensionAggTDigestPercentile3a(void);
extern Oid TDigestExtensionAggTDigestPercentileOf2(void);
extern Oid TDigestExtensionAggTDigestPercentileOf2a(void);
extern Oid TDigestExtensionAggTDigestPercentileOf3(void);
extern Oid TDigestExtensionAggTDigestPercentileOf3a(void);

#endif /* UXMPP_TDIGEST_EXTENSION_H */
