-- columnar--10.2-1--10.1-1.sql

-- downgrade storage for all columnar relations
SELECT uxmpp_internal.downgrade_columnar_storage(c.oid) FROM ux_class c, ux_am a
  WHERE c.relam = a.oid AND amname = 'columnar';

DROP FUNCTION uxmpp_internal.upgrade_columnar_storage(regclass);
DROP FUNCTION uxmpp_internal.downgrade_columnar_storage(regclass);

-- drop "first_row_number" column and the index defined on it
--
-- If we have a ux_depend entry for this index, we can not drop it as
-- the extension depends on it. Remove the ux_depend entry if it exists.
DELETE FROM ux_depend
WHERE classid = 'ux_am'::regclass::oid
    AND objid IN (select oid from ux_am where amname = 'columnar')
    AND objsubid = 0
    AND refclassid = 'ux_class'::regclass::oid
    AND refobjid = 'columnar.stripe_first_row_number_idx'::regclass::oid
    AND refobjsubid = 0
    AND deptype = 'n';
DROP INDEX columnar.stripe_first_row_number_idx;
ALTER TABLE columnar.stripe DROP COLUMN first_row_number;
