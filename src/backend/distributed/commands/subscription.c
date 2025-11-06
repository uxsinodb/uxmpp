/*-------------------------------------------------------------------------
 *
 * subscription.c
 *    Commands for creating subscriptions
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#include "uxdb.h"

#include "safe_lib.h"

#include <string.h>

#include "commands/defrem.h"
#include "distributed/commands.h"
#include "distributed/connection_management.h"
#include "distributed/ux_version_constants.h"
#include "distributed/version_compat.h"
#include "libuxsql-fe.h"
#include "nodes/parsenodes.h"
#include "utils/builtins.h"


static char * GenerateConninfoWithAuth(char *conninfo);

/*
 * ProcessCreateSubscriptionStmt looks for a special uxmpp_use_authinfo option.
 * If it is set to true, then we'll expand the node's authinfo into the create
 * statement (see GenerateConninfoWithAuth).
 */
Node *
ProcessCreateSubscriptionStmt(CreateSubscriptionStmt *createSubStmt)
{
	ListCell *currCell = NULL;
	bool useAuthinfo = false;

	foreach(currCell, createSubStmt->options)
	{
		DefElem *defElem = (DefElem *) lfirst(currCell);

		if (strcmp(defElem->defname, compatible_backend ? "UXMPP_USE_AUTHINFO" : "uxmpp_use_authinfo") == 0)
		{
			useAuthinfo = defGetBoolean(defElem);

			createSubStmt->options = list_delete_cell(createSubStmt->options,
													  currCell);

			break;
		}
	}

	if (useAuthinfo)
	{
		createSubStmt->conninfo = GenerateConninfoWithAuth(createSubStmt->conninfo);
	}

	return (Node *) createSubStmt;
}


/*
 * GenerateConninfoWithAuth extracts the host and port from the provided libuxsql
 * conninfo string, using them to find an appropriate authinfo for the target
 * host. If such an authinfo is found, it is added to the (repalloc'd) string,
 * which is then returned.
 */
static char *
GenerateConninfoWithAuth(char *conninfo)
{
	StringInfo connInfoWithAuth = makeStringInfo();
	char *host = NULL, *user = NULL;
	int32 port = -1;
	UXSQLconninfoOption *option = NULL, *optionArray = NULL;

	optionArray = UXSQLconninfoParse(conninfo, NULL);
	if (optionArray == NULL)
	{
		ereport(ERROR, (errcode(ERRCODE_SYNTAX_ERROR),
						errmsg("not a valid libuxsql connection info string: %s",
							   conninfo)));
	}

	for (option = optionArray; option->keyword != NULL; option++)
	{
		if (option->val == NULL || option->val[0] == '\0')
		{
			continue;
		}

		if (UX_STRCASE_CMP(option->keyword, "host") == 0)
		{
			host = option->val;
		}
		else if (UX_STRCASE_CMP(option->keyword, "port") == 0)
		{
			port = ux_strtoint32(option->val);
		}
		else if (UX_STRCASE_CMP(option->keyword, "user") == 0)
		{
			user = option->val;
		}
	}

	/*
	 * In case of repetition of parameters in connection strings, last value
	 * wins. So first add the provided connection string, then global
	 * connection parameters, then node specific ones.
	 *
	 * Note that currently lists of parameters in ux_dist_authnode and
	 * uxmpp.node_conninfo do not overlap.
	 *
	 * The only overlapping parameter between these three lists is
	 * connect_timeout, which is assigned in conninfo (generated
	 * by CreateShardMoveSubscription) and is also allowed in
	 * uxmpp.node_conninfo. Prioritizing the value in uxmpp.node_conninfo
	 * over conninfo gives user the power to control this value.
	 */
	appendStringInfo(connInfoWithAuth, "%s %s", conninfo, NodeConninfo);
	if (host != NULL && port > 0 && user != NULL)
	{
		char *nodeAuthInfo = GetAuthinfo(host, port, user);
		appendStringInfo(connInfoWithAuth, " %s", nodeAuthInfo);
	}

	UXSQLconninfoFree(optionArray);

	return connInfoWithAuth->data;
}
