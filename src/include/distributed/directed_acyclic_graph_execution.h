/*-------------------------------------------------------------------------
 *
 * directed_acyclic_graph_execution.h
 *	  Execution logic for directed acyclic graph tasks.
 *
 * Copyright (c) UXmpp Data, Inc.
 *-------------------------------------------------------------------------
 */

#ifndef DIRECTED_ACYCLIC_GRAPH_EXECUTION_H
#define DIRECTED_ACYCLIC_GRAPH_EXECUTION_H

#include "uxdb.h"

#include "nodes/ux_list.h"

extern void ExecuteTasksInDependencyOrder(List *allTasks, List *excludedTasks,
										  List *jobIds);


#endif /* DIRECTED_ACYCLIC_GRAPH_EXECUTION_H */
