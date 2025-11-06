SELECT column_name FROM information_schema.columns WHERE table_name = 'uxmpp_locks' AND column_name NOT IN ('waitstart')
EXCEPT SELECT column_name FROM information_schema.columns WHERE table_name = 'ux_locks'
ORDER BY 1;

SELECT column_name FROM information_schema.columns WHERE table_name = 'ux_locks'
EXCEPT SELECT column_name FROM information_schema.columns WHERE table_name = 'uxmpp_locks'
ORDER BY 1;
