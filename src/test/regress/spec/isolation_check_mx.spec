session "s1"

step "check_mx"
{
    SHOW uxmpp.enable_metadata_sync;

    SELECT bool_and(metadatasynced) FROM ux_dist_node WHERE noderole = 'primary';
}

permutation "check_mx"
