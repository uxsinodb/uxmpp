-- list all uxdb objects belonging to the uxmpp extension
SELECT ux_catalog.ux_describe_object(classid, objid, 0) AS description
FROM ux_catalog.ux_depend, ux_catalog.ux_extension e
WHERE refclassid = 'ux_catalog.ux_extension'::ux_catalog.regclass
  AND refobjid = e.oid
  AND deptype = 'e'
  AND e.extname='uxmpp'
ORDER BY 1;
