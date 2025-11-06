/*-------------------------------------------------------------------------
 *
 * test/src/depase_shard_query.c
 *
 * This file contains functions to exercise deparsing of INSERT .. SELECT queries
 * for distributed tables.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#include "uxdb.h"
#include "c.h"
#include "fmgr.h"

#include <stddef.h>

#include "catalog/ux_type.h"
#include "distributed/listutils.h"
#include "distributed/coordinator_protocol.h"
#include "distributed/uxmpp_ruleutils.h"
#include "distributed/insert_select_planner.h"
#include "distributed/multi_router_planner.h"
#include "lib/stringinfo.h"
#include "nodes/makefuncs.h"
#include "nodes/nodes.h"
#include "nodes/parsenodes.h"
#include "nodes/ux_list.h"
#include "nodes/value.h"
#include "tcop/tcopprot.h"
#include "utils/array.h"
#include "utils/builtins.h"
#include "utils/palloc.h"


/* declarations for dynamic loading */
UX_FUNCTION_INFO_V1(deparse_shard_query_test);


Datum
deparse_shard_query_test(UX_FUNCTION_ARGS)
{
	text *queryString = UX_GETARG_TEXT_P(0);

	char *queryStringChar = text_to_cstring(queryString);
	/**
	* #102163
	* Wherever ux_parse_query is called, we need to convert it to our own handler to be compatible with Oracle syntax
	*/
	/* List *parseTreeList = ux_parse_query(queryStringChar); */
	List *parseTreeList = parse_query_auto_gram(queryStringChar);

	Node *parsetree = NULL;
	foreach_ptr(parsetree, parseTreeList)
	{
		List *queryTreeList = ux_analyze_and_rewrite_fixedparams((RawStmt *) parsetree,
																 queryStringChar,
																 NULL, 0, NULL);

		Query *query = NULL;
		foreach_ptr(query, queryTreeList)
		{
			StringInfo buffer = makeStringInfo();

			/* reoreder the target list only for INSERT .. SELECT queries */
			if (InsertSelectIntoUXmppTable(query))
			{
				RangeTblEntry *insertRte = linitial(query->rtable);
				RangeTblEntry *subqueryRte = lsecond(query->rtable);


				ReorderInsertSelectTargetLists(query, insertRte, subqueryRte);
			}

			deparse_shard_query(query, InvalidOid, 0, buffer);

			elog(INFO, "query: %s", buffer->data);
		}
	}

	UX_RETURN_VOID();
}
