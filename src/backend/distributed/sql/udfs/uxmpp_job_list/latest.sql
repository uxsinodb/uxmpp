CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_job_list ()
    RETURNS TABLE (
            job_id bigint,
            state ux_catalog.uxmpp_job_status,
            job_type name,
            description text,
            started_at timestamptz,
            finished_at timestamptz
)
    LANGUAGE SQL
    AS $fn$
    SELECT
        job_id,
        state,
        job_type,
        description,
        started_at,
        finished_at
    FROM
        ux_dist_background_job
    ORDER BY
        job_id
$fn$;
