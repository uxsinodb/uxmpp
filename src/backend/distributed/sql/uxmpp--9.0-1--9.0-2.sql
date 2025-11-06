-- Using the uxmpp schema is a bad idea since many environments use "uxmpp"
-- as the main user and the "uxmpp" schema then sits in front of the
-- search_path.
REVOKE USAGE ON SCHEMA uxmpp FROM public;

-- redefine distributed_tables_colocated to avoid using uxmpp schema
#include "udfs/distributed_tables_colocated/9.0-2.sql"

-- type was used in old version of distributed_tables_colocated
DROP TYPE uxmpp.colocation_placement_type;
