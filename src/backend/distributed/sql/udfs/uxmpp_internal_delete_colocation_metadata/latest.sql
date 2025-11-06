CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_internal_delete_colocation_metadata(
							colocation_id int)
    RETURNS void
    LANGUAGE C
    STRICT
    AS 'MODULE_PATHNAME';

COMMENT ON FUNCTION ux_catalog.uxmpp_internal_delete_colocation_metadata(int) IS
    'deletes a co-location group from ux_dist_colocation';
