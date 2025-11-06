select logicalrelid, autoconverted from ux_dist_partition
    where logicalrelid IN ('uxmpp_schema.uxmpp_local_autoconverted'::regclass,
                           'uxmpp_schema.uxmpp_local_not_autoconverted'::regclass);
