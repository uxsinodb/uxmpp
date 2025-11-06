/*-------------------------------------------------------------------------
 *
 * uxmpp_ruleutils.h
 *	  UXmpp ruleutils wrapper functions and exported UXsinoDB ruleutils
 *	  functions.
 *
 * Copyright (c) UXmpp Data, Inc.
 *-------------------------------------------------------------------------
 */

#ifndef UXMPP_RULEUTILS_H
#define UXMPP_RULEUTILS_H

#include "uxdb.h" /* IWYU pragma: keep */

#include "catalog/ux_sequence.h"
#include "commands/sequence.h"
#include "distributed/coordinator_protocol.h"
#include "lib/stringinfo.h"
#include "nodes/parsenodes.h"
#include "nodes/ux_list.h"

/* Function declarations for version independent UXmpp ruleutils wrapper functions */
extern char * ux_get_extensiondef_string(Oid tableRelationId);
extern Oid get_extension_schema(Oid ext_oid);
extern char * get_extension_version(Oid extensionId);
extern char * ux_get_serverdef_string(Oid tableRelationId);
extern char * ux_get_sequencedef_string(Oid sequenceRelid);
extern Form_ux_sequence ux_get_sequencedef(Oid sequenceRelationId);
extern char * ux_get_tableschemadef_string(Oid tableRelationId,
										   IncludeSequenceDefaults includeSequenceDefaults,
										   IncludeIdentities includeIdentityDefaults,
										   char *accessMethod);
extern void EnsureRelationKindSupported(Oid relationId);
extern char * ux_get_tablecolumnoptionsdef_string(Oid tableRelationId);
extern void deparse_shard_index_statement(IndexStmt *origStmt, Oid distrelid,
										  int64 shardid, StringInfo buffer);
extern void deparse_shard_reindex_statement(ReindexStmt *origStmt, Oid distrelid,
											int64 shardid, StringInfo buffer);
extern char * ux_get_indexclusterdef_string(Oid indexRelationId);
extern List * ux_get_table_grants(Oid relationId);
extern bool contain_nextval_expression_walker(Node *node, void *context);
extern char * ux_get_replica_identity_command(Oid tableRelationId);
extern List * ux_get_row_level_security_commands(Oid relationId);
extern const char * RoleSpecString(RoleSpec *spec, bool withQuoteIdentifier);
extern char * flatten_reloptions(Oid relid);

/* Function declarations for version dependent UXsinoDB ruleutils functions */
extern void ux_get_query_def(Query *query, StringInfo buffer);
bool get_merged_argument_list(CallStmt *stmt, List **mergedNamedArgList,
							  Oid **mergedNamedArgTypes, List **mergedArgumentList,
							  int *totalArguments);
char * ux_get_rule_expr(Node *expression);
extern void deparse_shard_query(Query *query, Oid distrelid, int64 shardid,
								StringInfo buffer);
extern char * generate_relation_name(Oid relid, List *namespaces);
extern char * generate_qualified_relation_name(Oid relid);
extern char * generate_operator_name(Oid operid, Oid arg1, Oid arg2);
extern List * getOwnedSequences_internal(Oid relid, AttrNumber attnum, char deptype);
extern void AppendOptionListToString(StringInfo stringData, List *options);


#endif /* UXMPP_RULEUTILS_H */
