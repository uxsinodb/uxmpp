--
-- MULTI_METADATA_ACCESS
--

SET uxmpp.next_shard_id TO 1360000;

CREATE USER no_access;
SET ROLE no_access;

-- list relations in the uxmpp extension without sufficient privileges
SELECT ux_class.oid::regclass
FROM ux_class
    JOIN ux_namespace nsp ON (ux_class.relnamespace = nsp.oid)
    JOIN ux_depend dep ON(objid = ux_class.oid)
    JOIN ux_extension ext ON (ext.oid = dep.refobjid)
WHERE
    refclassid = 'ux_extension'::regclass
    AND classid ='ux_class'::regclass
    AND ext.extname = 'uxmpp'
    AND nsp.nspname = 'ux_catalog'
    AND NOT has_table_privilege(ux_class.oid, 'select')
ORDER BY 1;


RESET role;
DROP USER no_access;
