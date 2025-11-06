/*-------------------------------------------------------------------------
 *
 * ux_dist_background_task_depend.h
 *	  definition of the relation that holds which tasks depend on each
 *	  other.
 *
 * Copyright (c) UXmpp Data, Inc.
 *
 *-------------------------------------------------------------------------
 */

#ifndef UXMPP_UX_DIST_BACKGROUND_TASK_DEPEND_H
#define UXMPP_UX_DIST_BACKGROUND_TASK_DEPEND_H

typedef struct FormData_ux_dist_background_task_depend
{
	int64 job_id;
	int64 task_id;
	int64 depends_on;
#ifdef CATALOG_VARLEN           /* variable-length fields start here */
#endif
} FormData_ux_dist_background_task_depend;
typedef FormData_ux_dist_background_task_depend *Form_ux_dist_background_task_depend;


/* ----------------
 *      compiler constants for ux_dist_background_task_depend
 * ----------------
 */
#define Natts_ux_dist_background_task_depend 3
#define Anum_ux_dist_background_task_depend_job_id 1
#define Anum_ux_dist_background_task_depend_task_id 2
#define Anum_ux_dist_background_task_depend_depends_on 3

#endif /* UXMPP_UX_DIST_BACKGROUND_TASK_DEPEND_H */
