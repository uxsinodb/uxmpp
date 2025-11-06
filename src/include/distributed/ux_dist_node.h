/*-------------------------------------------------------------------------
 *
 * ux_dist_node.h
 *	  definition of the relation that holds the nodes on the cluster (ux_dist_node).
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#ifndef UX_DIST_NODE_H
#define UX_DIST_NODE_H

/* ----------------
 *      compiler constants for ux_dist_node
 * ----------------
 *
 *  n.b. uxmpp_add_node, uxmpp_add_inactive_node, and uxmpp_activate_node all
 *  directly return ux_dist_node tuples. This means their definitions (and
 *  in particular their OUT parameters) must be changed whenever the definition of
 *  ux_dist_node changes.
 */
#define Natts_ux_dist_node 11
#define Anum_ux_dist_node_nodeid 1
#define Anum_ux_dist_node_groupid 2
#define Anum_ux_dist_node_nodename 3
#define Anum_ux_dist_node_nodeport 4
#define Anum_ux_dist_node_noderack 5
#define Anum_ux_dist_node_hasmetadata 6
#define Anum_ux_dist_node_isactive 7
#define Anum_ux_dist_node_noderole 8
#define Anum_ux_dist_node_nodecluster 9
#define Anum_ux_dist_node_metadatasynced 10
#define Anum_ux_dist_node_shouldhaveshards 11

#define GROUPID_SEQUENCE_NAME "ux_dist_groupid_seq"
#define NODEID_SEQUENCE_NAME "ux_dist_node_nodeid_seq"

#endif /* UX_DIST_NODE_H */
