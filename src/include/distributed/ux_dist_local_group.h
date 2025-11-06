/*-------------------------------------------------------------------------
 *
 * ux_dist_local_group.h
 *	  definition of the relation that holds the local group id (ux_dist_local_group).
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#ifndef UX_DIST_LOCAL_GROUP_H
#define UX_DIST_LOCAL_GROUP_H

/* ----------------
 *		ux_dist_local_group definition.
 * ----------------
 */
typedef struct FormData_ux_dist_local_group
{
	int groupid;
} FormData_ux_dist_local_group;

/* ----------------
 *      FormData_ux_dist_local_group corresponds to a pointer to a tuple with
 *      the format of ux_dist_local_group relation.
 * ----------------
 */
typedef FormData_ux_dist_local_group *Form_ux_dist_local_group;

/* ----------------
 *      compiler constants for ux_dist_local_group
 * ----------------
 */
#define Natts_ux_dist_local_group 1
#define Anum_ux_dist_local_groupid 1

#endif /* UX_DIST_LOCAL_GROUP_H */
