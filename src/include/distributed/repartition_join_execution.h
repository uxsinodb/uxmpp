/*-------------------------------------------------------------------------
 *
 * repartition_join_execution.h
 *	  Execution logic for repartition queries.
 *
 * Copyright (c) UXmpp Data, Inc.
 *-------------------------------------------------------------------------
 */

#ifndef REPARTITION_JOIN_EXECUTION_H
#define REPARTITION_JOIN_EXECUTION_H

#include "nodes/ux_list.h"

extern List * ExecuteDependentTasks(List *taskList, Job *topLevelJob);


#endif /* REPARTITION_JOIN_EXECUTION_H */
