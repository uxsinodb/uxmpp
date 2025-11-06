/*-------------------------------------------------------------------------
 *
 * uxmpp_custom_scan.h
 *	  Export all custom scan and custom exec methods.
 *
 * Copyright (c) UXmpp Data, Inc.
 *-------------------------------------------------------------------------
 */

#ifndef UXMPP_CUSTOM_SCAN_H
#define UXMPP_CUSTOM_SCAN_H

#include "distributed/distributed_planner.h"
#include "distributed/multi_server_executor.h"
#include "executor/execdesc.h"
#include "nodes/plannodes.h"

typedef struct UXmppScanState
{
	CustomScanState customScanState;  /* underlying custom scan node */

	/* function that gets called before uxdb starts its execution */
	bool finishedPreScan;          /* flag to check if the pre scan is finished */
	void (*PreExecScan)(struct UXmppScanState *scanState);

	DistributedPlan *distributedPlan; /* distributed execution plan */
	MultiExecutorType executorType;   /* distributed executor type */
	bool finishedRemoteScan;          /* flag to check if remote scan is finished */
	Tuplestorestate *tuplestorestate; /* tuple store to store distributed results */
} UXmppScanState;


/* custom scan methods for all executors */
extern CustomScanMethods AdaptiveExecutorCustomScanMethods;
extern CustomScanMethods NonPushableInsertSelectCustomScanMethods;
extern CustomScanMethods DelayedErrorCustomScanMethods;


extern void RegisterUXmppCustomScanMethods(void);
extern void UXmppExplainScan(CustomScanState *node, List *ancestors, struct
							 ExplainState *es);
extern TupleDesc ScanStateGetTupleDescriptor(UXmppScanState *scanState);
extern EState * ScanStateGetExecutorState(UXmppScanState *scanState);

extern CustomScan * FetchUXmppCustomScanIfExists(Plan *plan);
extern bool IsUXmppPlan(Plan *plan);
extern bool IsUXmppCustomScan(Plan *plan);

#endif /* UXMPP_CUSTOM_SCAN_H */
