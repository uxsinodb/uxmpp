/*-------------------------------------------------------------------------
 *
 * ux_dist_cleanup.h
 *	  definition of the relation that holds the resources to be cleaned up
 *	  in cluster (ux_dist_cleanup).
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#ifndef UX_DIST_CLEANUP_H
#define UX_DIST_CLEANUP_H

/* ----------------
 *      compiler constants for ux_dist_cleanup
 * ----------------
 */

#define Natts_ux_dist_cleanup 6
#define Anum_ux_dist_cleanup_record_id 1
#define Anum_ux_dist_cleanup_operation_id 2
#define Anum_ux_dist_cleanup_object_type 3
#define Anum_ux_dist_cleanup_object_name 4
#define Anum_ux_dist_cleanup_node_group_id 5
#define Anum_ux_dist_cleanup_policy_type 6

/* Begin added by huyn for #183446 at 2023/06/29 reviewer:houjx,jinsq */
#define UX_CATALOG compatible_backend ? "UX_CATALOG" : "ux_catalog"
#define UX_DIST_CLEANUP compatible_backend ? "UX_DIST_CLEANUP" : "ux_dist_cleanup"
#define OPERATIONID_SEQUENCE_NAME compatible_backend ? "UX_DIST_OPERATIONID_SEQ" : "ux_dist_operationid_seq"
#define CLEANUPRECORDID_SEQUENCE_NAME compatible_backend ? "UX_DIST_CLEANUP_RECORDID_SEQ" : "ux_dist_cleanup_recordid_seq"
/* END added by huyn for #183446 at 2023/06/29 reviewer:houjx,jinsq */

#endif /* UX_DIST_CLEANUP_H */
