CREATE OR REPLACE FUNCTION ux_catalog.uxmpp_internal_local_blocked_processes(
		    OUT waiting_global_pid int8,
                    OUT waiting_pid int4,
                    OUT waiting_node_id int4,
                    OUT waiting_transaction_num int8,
                    OUT waiting_transaction_stamp timestamptz,
                    OUT blocking_global_pid int8,
                    OUT blocking_pid int4,
                    OUT blocking_node_id int4,
                    OUT blocking_transaction_num int8,
                    OUT blocking_transaction_stamp timestamptz,
                    OUT blocking_transaction_waiting bool)
RETURNS SETOF RECORD
LANGUAGE C STRICT
AS $$MODULE_PATHNAME$$, $$uxmpp_internal_local_blocked_processes$$;
COMMENT ON FUNCTION ux_catalog.uxmpp_internal_local_blocked_processes()
IS 'returns all local lock wait chains, that start from any uxmpp backend';
