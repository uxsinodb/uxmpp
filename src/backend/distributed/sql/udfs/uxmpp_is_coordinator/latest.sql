CREATE FUNCTION ux_catalog.uxmpp_is_coordinator()
 RETURNS bool
 LANGUAGE c
 STRICT
AS 'MODULE_PATHNAME', $$uxmpp_is_coordinator$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_is_coordinator()
 IS 'returns whether the current node is a coordinator';

CREATE FUNCTION ux_catalog.uxmpp_is_master()
 RETURNS bool
 LANGUAGE c
 STRICT
AS 'MODULE_PATHNAME', $$uxmpp_is_master$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_is_master()
 IS 'returns whether the current node is a master';