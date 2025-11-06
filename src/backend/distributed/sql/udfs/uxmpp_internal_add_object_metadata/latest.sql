CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_internal_add_object_metadata(
							typeText text,
                            objNames text[],
                            objArgs text[],
							distribution_argument_index int,
                            colocationid int,
                            force_delegation bool)
    RETURNS void
    LANGUAGE C
    STRICT
    AS 'MODULE_PATHNAME';

COMMENT ON FUNCTION ux_catalog.uxmpp_internal_add_object_metadata(text,text[],text[],int,int,bool) IS
    'Inserts distributed object into ux_dist_object';
