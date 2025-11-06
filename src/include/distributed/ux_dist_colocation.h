/*-------------------------------------------------------------------------
 *
 * ux_dist_colocation.h
 *	  definition of the relation that holds the colocation information on the
 *	  cluster (ux_dist_colocation).
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#ifndef UX_DIST_COLOCATION_H
#define UX_DIST_COLOCATION_H

/* ----------------
 *		ux_dist_colocation definition.
 * ----------------
 */
typedef struct FormData_ux_dist_colocation
{
	uint32 colocationid;
	uint32 shardcount;
	uint32 replicationfactor;
	Oid distributioncolumntype;
	Oid distributioncolumncollation;
} FormData_ux_dist_colocation;

/* ----------------
 *      Form_ux_dist_colocation corresponds to a pointer to a tuple with
 *      the format of ux_dist_colocation relation.
 * ----------------
 */
typedef FormData_ux_dist_colocation *Form_ux_dist_colocation;

/* ----------------
 *      compiler constants for ux_dist_colocation
 * ----------------
 */
#define Natts_ux_dist_colocation 5
#define Anum_ux_dist_colocation_colocationid 1
#define Anum_ux_dist_colocation_shardcount 2
#define Anum_ux_dist_colocation_replicationfactor 3
#define Anum_ux_dist_colocation_distributioncolumntype 4
#define Anum_ux_dist_colocation_distributioncolumncollation 5

#define COLOCATIONID_SEQUENCE_NAME "ux_dist_colocationid_seq"


#endif /* UX_DIST_COLOCATION_H */
