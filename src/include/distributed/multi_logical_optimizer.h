/*-------------------------------------------------------------------------
 *
 * multi_logical_optimizer.h
 *	  Type and function declarations for optimizing multi-relation based logical
 *	  plans.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 * $Id$
 *
 *-------------------------------------------------------------------------
 */

#ifndef MULTI_LOGICAL_OPTIMIZER_H
#define MULTI_LOGICAL_OPTIMIZER_H

#include "distributed/metadata_utility.h"
#include "distributed/multi_logical_planner.h"
#include "distributed/relation_restriction_equivalence.h"


/* Definitions local to logical plan optimizer */
#define DIVISION_OPER_NAME "/"
#define DISABLE_LIMIT_APPROXIMATION -1
#define DISABLE_DISTINCT_APPROXIMATION 0.0
#define ARRAY_CAT_AGGREGATE_NAME (compatible_backend ? "ARRAY_CAT_AGG": "array_cat_agg")
#define JSONB_CAT_AGGREGATE_NAME (compatible_backend ? "JSONB_CAT_AGG": "jsonb_cat_agg")
#define JSON_CAT_AGGREGATE_NAME (compatible_backend ? "JSON_CAT_AGG" : "json_cat_agg")
#define WORKER_PARTIAL_AGGREGATE_NAME (compatible_backend ? "WORKER_PARTIAL_AGG" : "worker_partial_agg")
#define COORD_COMBINE_AGGREGATE_NAME (compatible_backend ? "COORD_COMBINE_AGG": "coord_combine_agg")
/* Begin add by jinshengqiang for #159846 at 2022/10/31 reviewer:huyuanni */
#define WORKER_COLUMN_FORMAT (compatible_backend ? "WORKER_COLUMN_%d" : "worker_column_%d")
/* End add by jinshengqiang for #159846 at 2022/10/31 reviewer:huyuanni */

/* Definitions related to count(distinct) approximations */
#define HLL_EXTENSION_NAME (compatible_backend ? "HLL" : "hll")
#define HLL_TYPE_NAME (compatible_backend ? "HLL" : "hll")
#define HLL_HASH_INTEGER_FUNC_NAME (compatible_backend ? "HLL_HASH_INTEGER" :"hll_hash_integer")
#define HLL_HASH_BIGINT_FUNC_NAME (compatible_backend ? "HLL_HASH_BIGINT" : "hll_hash_bigint")
#define HLL_HASH_TEXT_FUNC_NAME (compatible_backend ? "HLL_HASH_TEXT" : "hll_hash_text")
#define HLL_HASH_ANY_FUNC_NAME (compatible_backend ? "HLL_HASH_ANY" : "hll_hash_any")
#define HLL_ADD_AGGREGATE_NAME (compatible_backend ? "HLL_ADD_AGG" : "hll_add_agg")
#define HLL_UNION_AGGREGATE_NAME (compatible_backend ? "HLL_UNION_AGG" : "hll_union_agg")
#define HLL_CARDINALITY_FUNC_NAME (compatible_backend ? "HLL_CARDINALITY" : "hll_cardinality")
#define HLL_FORCE_GROUPAGG_GUC_NAME (compatible_backend ? "HLL.FORCE_GROUPAGG" : "hll.force_groupagg")

/* Definitions related to Top-N approximations */
#define TOPN_ADD_AGGREGATE_NAME (compatible_backend ? "TOPN_ADD_AGG" : "topn_add_agg")
#define TOPN_UNION_AGGREGATE_NAME (compatible_backend ? "TOPN_UNION_AGG" : "topn_union_agg")


/*
 * AggregateType represents an aggregate function's type, where the function is
 * used in the context of a query. We use this function type to determine how to
 * modify the plan when creating the logical distributed plan.
 *
 * Please note that the order of values in this enumeration is tied to the order
 * of elements in the following AggregateNames array. This order needs to be
 * preserved.
 */
typedef enum
{
	AGGREGATE_INVALID_FIRST = 0,
	AGGREGATE_AVERAGE = 1,
	AGGREGATE_MIN = 2,
	AGGREGATE_MAX = 3,
	AGGREGATE_SUM = 4,
	AGGREGATE_COUNT = 5,
	AGGREGATE_ARRAY_AGG = 6,
	AGGREGATE_JSONB_AGG = 7,
	AGGREGATE_JSONB_OBJECT_AGG = 8,
	AGGREGATE_JSON_AGG = 9,
	AGGREGATE_JSON_OBJECT_AGG = 10,
	AGGREGATE_BIT_AND = 11,
	AGGREGATE_BIT_OR = 12,
	AGGREGATE_BOOL_AND = 13,
	AGGREGATE_BOOL_OR = 14,
	AGGREGATE_EVERY = 15,
	AGGREGATE_HLL_ADD = 16,
	AGGREGATE_HLL_UNION = 17,
	AGGREGATE_TOPN_ADD_AGG = 18,
	AGGREGATE_TOPN_UNION_AGG = 19,
	AGGREGATE_ANY_VALUE = 20,

	/* support for github.com/tvondra/tdigest */
	AGGREGATE_TDIGEST_COMBINE = 21,
	AGGREGATE_TDIGEST_ADD_DOUBLE = 22,
	AGGREGATE_TDIGEST_PERCENTILE_ADD_DOUBLE = 23,
	AGGREGATE_TDIGEST_PERCENTILE_ADD_DOUBLEARRAY = 24,
	AGGREGATE_TDIGEST_PERCENTILE_TDIGEST_DOUBLE = 25,
	AGGREGATE_TDIGEST_PERCENTILE_TDIGEST_DOUBLEARRAY = 26,
	AGGREGATE_TDIGEST_PERCENTILE_OF_ADD_DOUBLE = 27,
	AGGREGATE_TDIGEST_PERCENTILE_OF_ADD_DOUBLEARRAY = 28,
	AGGREGATE_TDIGEST_PERCENTILE_OF_TDIGEST_DOUBLE = 29,
	AGGREGATE_TDIGEST_PERCENTILE_OF_TDIGEST_DOUBLEARRAY = 30,

	/* AGGREGATE_CUSTOM must come last */
	AGGREGATE_CUSTOM_COMBINE = 31,
	AGGREGATE_CUSTOM_ROW_GATHER = 32,
} AggregateType;


/* Enumeration for uxmpp.coordinator_aggregation GUC */
typedef enum
{
	COORDINATOR_AGGREGATION_DISABLED,
	COORDINATOR_AGGREGATION_ROW_GATHER,
} CoordinatorAggregationStrategyType;


/*
 * PushDownStatus indicates whether a node can be pushed down below its child
 * using the commutative and distributive relational algebraic properties.
 */
typedef enum
{
	PUSH_DOWN_INVALID_FIRST = 0,
	PUSH_DOWN_VALID = 1,
	PUSH_DOWN_NOT_VALID = 2,
	PUSH_DOWN_SPECIAL_CONDITIONS = 3
} PushDownStatus;


/*
 * PullUpStatus indicates whether a node can be pulled up above its parent using
 * the commutative and factorizable relational algebraic properties.
 */
typedef enum
{
	PULL_UP_INVALID_FIRST = 0,
	PULL_UP_VALID = 1,
	PULL_UP_NOT_VALID = 2
} PullUpStatus;


/*
 * AggregateNames is an array that stores cstring names for aggregate functions;
 * these cstring names act as an intermediary when mapping aggregate function
 * oids to AggregateType enumerations. For this mapping to occur, we use the
 * aggregate function oid to find the corresponding cstring name in ux_proc. We
 * then compare that name against entries in this array, and return the
 * appropriate AggregateType value.
 *
 * Please note that the order of elements in this array is tied to the order of
 * values in the preceding AggregateType enum. This order needs to be preserved.
 */
static const char *const AggregateNames[] = {
	"invalid", "avg", "min", "max",
	"sum", "count", "array_agg",
	"jsonb_agg", "jsonb_object_agg",
	"json_agg", "json_object_agg",
	"bit_and", "bit_or", "bool_and", "bool_or", "every",
	"hll_add_agg", "hll_union_agg",
	"topn_add_agg", "topn_union_agg",
	"any_value"
};

/* Begin add by jinshengqiang for #159846 at 2022/10/11 reviewer:huyuanni */
static const char *const AggregateNamesCompatible[] = {
        "INVALID", "AVG", "MIN", "MAX",
        "SUM", "COUNT", "ARRAY_AGG",
        "JSONB_AGG", "JSONB_OBJECT_AGG",
        "JSON_AGG", "JSON_OBJECT_AGG",
        "BIT_AND", "BIT_OR", "BOOL_AND", "BOOL_OR", "EVERY",
        "HLL_ADD_AGG", "HLL_UNION_AGG",
        "TOPN_ADD_AGG", "TOPN_UNION_AGG",
        "ANY_VALUE"
};
/* End add by jinshengqiang for #159846 at 2022/10/11 reviewer:huyuanni */

/* Config variable managed via guc.c */
extern int LimitClauseRowFetchCount;
extern double CountDistinctErrorRate;
extern int CoordinatorAggregationStrategy;


/* Function declaration for optimizing logical plans */
extern void MultiLogicalPlanOptimize(MultiTreeRoot *multiTree);

/* Function declaration for getting partition method for the given relation */
extern char PartitionMethod(Oid relationId);

/* Function declaration for helper functions in subquery pushdown */
extern bool GroupedByColumn(List *groupClauseList, List *targetList, Var *column);
extern List * SubqueryMultiTableList(MultiNode *multiNode);
extern List * GroupTargetEntryList(List *groupClauseList, List *targetEntryList);
extern bool ExtractQueryWalker(Node *node, List **queryList);
extern bool IsPartitionColumn(Expr *columnExpression, Query *query, bool skipOuterVars);
extern void FindReferencedTableColumn(Expr *columnExpression, List *parentQueryList,
									  Query *query, Var **column,
									  RangeTblEntry **rteContainingReferencedColumn,
									  bool skipOuterVars);
extern char * WorkerColumnName(AttrNumber resno);
extern bool IsGroupBySubsetOfDistinct(List *groupClauses, List *distinctClauses);
extern bool TargetListHasAggregates(List *targetEntryList);

#endif   /* MULTI_LOGICAL_OPTIMIZER_H */
