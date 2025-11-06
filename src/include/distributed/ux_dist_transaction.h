/*-------------------------------------------------------------------------
 *
 * ux_dist_transaction.h
 *	  definition of the "transaction" relation (ux_dist_transaction).
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#ifndef UX_DIST_TRANSACTION_H
#define UX_DIST_TRANSACTION_H


/* ----------------
 *		ux_dist_transaction definition.
 * ----------------
 */
typedef struct FormData_ux_dist_transaction
{
	int32 groupid;             /* id of the replication group */
	text gid;                  /* global transaction identifier */
} FormData_ux_dist_transaction;


/* ----------------
 *      Form_ux_dist_transactions corresponds to a pointer to a tuple with
 *      the format of ux_dist_transactions relation.
 * ----------------
 */
typedef FormData_ux_dist_transaction *Form_ux_dist_transaction;


/* ----------------
 *      compiler constants for ux_dist_transaction
 * ----------------
 */
#define Natts_ux_dist_transaction 2
#define Anum_ux_dist_transaction_groupid 1
#define Anum_ux_dist_transaction_gid 2


#endif   /* UX_DIST_TRANSACTION_H */
