-- UXmpp upgrades are finished by calling a procedure

-- this is a transactional procedure, so rollback should be fine
BEGIN;
	CALL uxmpp_finish_uxmpp_upgrade();
ROLLBACK;

-- do the actual job
CALL uxmpp_finish_uxmpp_upgrade();

-- show that the upgrade is successfull

SELECT metadata->>'last_upgrade_version' = extversion
FROM ux_dist_node_metadata, ux_extension WHERE extname = 'uxmpp';

-- idempotent, should be called multiple times
-- still, do not NOTICE the version as it changes per release
SET client_min_messages TO WARNING;
CALL uxmpp_finish_uxmpp_upgrade();
