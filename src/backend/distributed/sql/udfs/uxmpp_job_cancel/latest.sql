CREATE FUNCTION ux_catalog.uxmpp_job_cancel(jobid bigint)
    RETURNS VOID
    LANGUAGE C STRICT
    AS 'MODULE_PATHNAME',$$uxmpp_job_cancel$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_job_cancel(jobid bigint)
    IS 'cancel a scheduled or running job and all of its tasks that didn''t finish yet';

GRANT EXECUTE ON FUNCTION ux_catalog.uxmpp_job_cancel(jobid bigint) TO PUBLIC;
