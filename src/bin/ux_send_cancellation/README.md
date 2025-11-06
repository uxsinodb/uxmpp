# ux_send_cancellation

ux_send_cancellation is a program for manually sending a cancellation
to a Uxdb endpoint. It is effectively a command-line version of
UXSQLcancel in libuxsql, but it can use any PID or cancellation key.

We use ux_send_cancellation primarily to propagate cancellations between uxbouncers
behind a load balancer. Since the cancellation protocol involves
opening a new connection, the new connection may go to a different
node that does not recognize the cancellation key. To handle that
scenario, we modified uxbouncer to pass unrecognized cancellation
keys to a shell command.

Users can configure the cancellation_command, which will be run with:
```
<cancellation_command> <client ip> <client port> <pid> <cancel key>
```

Note that uxbouncer does not use actual PIDs. Instead, it generates PID and cancellation key together a random 8-byte number. This makes the chance of collisions exceedingly small.

By providing ux_send_cancellation as part of UXmpp, we can use a shell script that uxbouncer invokes to propagate the cancellation to all *other* worker nodes in the same cluster, for example:

```bash
#!/bin/sh
remote_ip=$1
remote_port=$2
pid=$3
cancel_key=$4

uxdb_path=/usr/uxsql-14/bin
uxbouncer_port=6432

nodes_query="select nodename from ux_dist_node where groupid > 0 and groupid not in (select groupid from ux_dist_local_group) and nodecluster = current_setting('uxmpp.cluster_name')"

# Get hostnames of other worker nodes in the cluster, and send cancellation to their uxbouncers
$uxdb_path/uxsql -c "$nodes_query" -tAX | xargs -n 1 sh -c "$uxdb_path/ux_send_cancellation $pid $cancel_key \$0 $uxbouncer_port"
```

One thing we need to be careful about is that the cancellations do not get forwarded
back-and-forth. This is handled in uxbouncer by setting the last bit of all generated
cancellation keys (sent to clients) to 1, and setting the last bit of all forwarded bits to 0.
That way, when a uxbouncer receives a cancellation key with the last bit set to 0,
it knows it is from another uxbouncer and should not forward further, and should set
the last bit to 1 when comparing to stored cancellation keys.

Another thing we need to be careful about is that the integers should be encoded
as big endian on the wire.
