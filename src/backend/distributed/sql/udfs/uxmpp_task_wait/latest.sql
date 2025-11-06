CREATE FUNCTION ux_catalog.uxmpp_task_wait(taskid bigint, desired_status ux_catalog.uxmpp_task_status DEFAULT NULL)
    RETURNS VOID
    LANGUAGE C
    AS 'MODULE_PATHNAME',$$uxmpp_task_wait$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_task_wait(taskid bigint, desired_status ux_catalog.uxmpp_task_status)
    IS 'blocks till the task identified by taskid is at the specified status, or reached a terminal status. Only waits for terminal status when no desired_status was specified. The return value indicates if the desired status was reached or not. When no desired status was specified it will assume any terminal status was desired';

GRANT EXECUTE ON FUNCTION ux_catalog.uxmpp_task_wait(taskid bigint, desired_status ux_catalog.uxmpp_task_status) TO PUBLIC;
