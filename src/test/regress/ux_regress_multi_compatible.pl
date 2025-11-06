#!/usr/bin/perl -w
#----------------------------------------------------------------------
#
# ux_regress_multi_compatible.pl - Test runner for UXmpp
#
# Portions Copyright (c) UXmpp Data, Inc.
# Portions Copyright (c) 1996-2015, PostgreSQL Global Development Group
# Portions Copyright (c) 1994, Regents of the University of California
#
# src/test/regress/ux_regress_multi_compatible.pl
#
#----------------------------------------------------------------------

use strict;
use warnings;

use Fcntl;
use Getopt::Long;
use File::Basename;
use File::Spec::Functions;
use File::Path qw(make_path remove_tree);
use Config;
use POSIX qw( WNOHANG mkfifo );
use Cwd 'abs_path';

my $regressdir = (File::Spec->splitpath(__FILE__))[1];


sub Usage()
{
    print "ux_regress_multi - UXmpp test runner\n";
    print "\n";
    print "Usage:\n";
    print "  ux_regress_multi [MULTI OPTIONS] -- [UX REGRESS OPTS]\n";
    print "\n";
    print "Multi Options:\n";
    print "  --isolationtester   	Run isolationtester tests instead of plain tests\n";
    print "  --vanillatest       	Run uxdb tests with uxmpp loaded as shared preload library\n";
    print "  --bindir            	Path to uxdb binary directory\n";
    print "  --libdir            	Path to uxdb library directory\n";
    print "  --uxdb-builddir 	Path to uxdb build directory\n";
    print "  --uxdb-srcdir   	Path to uxdb build directory\n";
    print "  --uxxsdir           	Path to the UXXS directory\n";
    print "  --load-extension    	Extensions to install in all nodes\n";
    print "  --server-option     	Config option to pass to the server\n";
    print "  --valgrind          	Run server via valgrind\n";
    print "  --valgrind-path     	Path to the valgrind executable\n";
    print "  --valgrind-log-file	Path to the write valgrind logs\n";
    print "  --ux_ctl-timeout    	Timeout for ux_ctl\n";
    print "  --connection-timeout	Timeout for connecting to worker nodes\n";
    print "  --mitmproxy        	Start a mitmproxy for one of the workers\n";
    exit 1;
}

my $TMP_CHECKDIR = 'compatible_testcase/tmp_check';
#my $TMP_CHECKDIR = 'tmp_check';
my $TMP_BINDIR = 'tmp-bin';
my $MASTERDIR = 'master';
my $MASTER_FOLLOWERDIR = 'master-follower';

# Option parsing
my $isolationtester = 0;
my $vanillatest = 0;
my $followercluster = 0;
my $bindir = "";
my $libdir = undef;
my $uxxsdir = "";
my $uxdbBuilddir = "";
my $uxmppAbsSrcdir = "";
my $uxdbSrcdir = "";
my $majorversion = "";
my $synchronousReplication = "";
my @extensions = ();
my @userUxOptions = ();
my %fdws = ();
my %fdwServers = ();
my %functions = ();
my $valgrind = 0;
my $valgrindPath = "valgrind";
my $valgrindLogFile = "valgrind_test_log.txt";
my $uxCtlTimeout = undef;
my $connectionTimeout = 5000;
my $useMitmproxy = 0;
my $mitmFifoPath = catfile($TMP_CHECKDIR, "mitmproxy.fifo");
my $conninfo = "";
my $publicWorker1Host = "localhost";
my $publicWorker2Host = "localhost";

my $serversAreShutdown = "TRUE";
my $usingWindows = 0;
my $mitmPid = 0;

if ($Config{osname} eq "MSWin32")
{
	$usingWindows = 1;
};

GetOptions(
    'isolationtester' => \$isolationtester,
    'vanillatest' => \$vanillatest,
    'follower-cluster' => \$followercluster,
    'bindir=s' => \$bindir,
    'libdir=s' => \$libdir,
    'uxxsdir=s' => \$uxxsdir,
    'uxdb-builddir=s' => \$uxdbBuilddir,
    'uxdb-srcdir=s' => \$uxdbSrcdir,
    'uxmpp_abs_srcdir=s' => \$uxmppAbsSrcdir,
    'majorversion=s' => \$majorversion,
    'load-extension=s' => \@extensions,
    'server-option=s' => \@userUxOptions,
    'valgrind' => \$valgrind,
    'valgrind-path=s' => \$valgrindPath,
    'valgrind-log-file=s' => \$valgrindLogFile,
    'ux_ctl-timeout=s' => \$uxCtlTimeout,
    'connection-timeout=s' => \$connectionTimeout,
    'mitmproxy' => \$useMitmproxy,
    'conninfo=s' => \$conninfo,
    'worker-1-public-hostname=s' => \$publicWorker1Host,
    'worker-2-public-hostname=s' => \$publicWorker2Host,
    'help' => sub { Usage() });

my $fixopen = "$bindir/uxdb.fixopen";
my @ux_ctl_args = ();
if (-e $fixopen)
{
	push(@ux_ctl_args, "-p");
	push(@ux_ctl_args, $fixopen);
}

# Update environment to include [DY]LD_LIBRARY_PATH/LIBDIR/etc -
# pointing to the libdir - that's required so the right version of
# libuxsql, uxmpp et al is being picked up.
#
# XXX: There's some issues with el capitan's SIP here, causing
# DYLD_LIBRARY_PATH not being inherited if SIP is enabled. That's a
# known problem, present in uxdb itself as well.
if (defined $libdir)
{
    $ENV{LD_LIBRARY_PATH} = "$libdir:".($ENV{LD_LIBRARY_PATH} || '');
    $ENV{DYLD_LIBRARY_PATH} = "$libdir:".($ENV{DYLD_LIBRARY_PATH} || '');
    $ENV{LIBPATH} = "$libdir:".($ENV{LIBPATH} || '');
    $ENV{PATH} = "$libdir:".($ENV{PATH} || '');
}

# Put $bindir to the end of PATH. We want to prefer system binaries by
# default (as e.g. new libuxsql and old uxsql can cause issues), but still
# want to find binaries if they're not in PATH.
if (defined $bindir)
{
    $ENV{PATH} = ($ENV{PATH} || '').":$bindir";
}


# Most people are used to unified diffs these days, rather than the
# context diffs ux_regress defaults to.  Change default to avoid
# everyone having to (re-)learn how to change that setting.  Also add
# a bit more context to make it easier to locate failed test sections.
#
# Also, ignore whitespace, without this the diffs on windows are unreadable
$ENV{UX_REGRESS_DIFF_OPTS} = '-dU10 -w';

my $plainRegress = "";
my $isolationRegress = "";
my $uxConfig = "";

if ($usingWindows)
{
	$plainRegress = "$bindir\\ux_regress.exe";
	$isolationRegress = "$bindir\\ux_isolation_regress.exe";
	$uxConfig = "$bindir\\ux_config.exe";
}
else
{
	$plainRegress = "$uxxsdir/src/test/regress/ux_regress";
	$isolationRegress = "${uxdbBuilddir}/src/test/isolation/ux_isolation_regress";
	$uxConfig = "$bindir/ux_config";

	if (-x "$uxxsdir/src/test/isolation/ux_isolation_regress")
	{
		$isolationRegress = "$uxxsdir/src/test/isolation/ux_isolation_regress";
	}
}

if ($isolationtester && ! -f "$isolationRegress")
{
    die <<"MESSAGE";

isolationtester not found at $isolationRegress.

isolationtester tests can only be run when source (detected as ${uxdbSrcdir})
and build (detected as ${uxdbBuilddir}) directory corresponding to $bindir
are present.

Additionally isolationtester in src/test/isolation needs to be built,
which it is not by default if tests have not been run. If the build
directory is present locally
"make -C ${uxdbBuilddir} all" should do the trick.
MESSAGE
}

my $vanillaRegress = catfile("${uxdbBuilddir}", "src", "test", "regress", "ux_regress");
my $vanillaSchedule = catfile(dirname("${uxxsdir}"), "regress", "parallel_schedule");

if ($vanillatest && ! (-f "$vanillaRegress" or -f "$vanillaSchedule"))
{
    die <<"MESSAGE";

ux_regress (for vanilla tests) not found at $vanillaRegress.

Vanilla tests can only be run when source (detected as ${uxdbSrcdir})
and build (detected as ${uxdbBuilddir}) directory corresponding to $bindir
are present.
MESSAGE
}

if ($useMitmproxy)
{
  system("mitmdump --version") == 0 or die "make sure mitmdump is on PATH";
}

# If uxCtlTimeout is defined, we will set related environment variable.
# This is generally used with valgrind because valgrind starts slow and we
# need to increase timeout.
if (defined $uxCtlTimeout)
{
    $ENV{UXCTLTIMEOUT} = "$uxCtlTimeout";
}

# We don't want valgrind to run ux_ctl itself, as that'd trigger a lot
# of spurious OS failures, e.g. in bash. So instead we have to replace
# the uxdb binary with a wrapper that exec's valgrind, which in
# turn then executes uxdb.  That's unfortunately at the moment the
# only reliable way to do this.
sub replace_uxdb
{
    if (-e catfile("$bindir", "uxdb.orig"))
    {
	print "wrapper exists\n";
    }
    else
    {
	print "moving $bindir/uxdb to $bindir/uxdb.orig\n";
	rename catfile("$bindir", "uxdb"), catfile("$bindir", "uxdb.orig")
	    or die "Could not move uxdb out of the way";
    }

    sysopen my $fh, catfile("$bindir", "uxdb"), O_CREAT|O_TRUNC|O_RDWR, 0700
	or die "Could not create uxdb wrapper at $bindir/uxdb";
    print $fh <<"END";
#!/bin/bash
exec $valgrindPath \\
    --quiet \\
    --suppressions=${uxdbSrcdir}/src/tools/valgrind.supp \\
    --trace-children=yes --track-origins=yes --read-var-info=no \\
    --leak-check=no \\
    --error-markers=VALGRINDERROR-BEGIN,VALGRINDERROR-END \\
    --max-stackframe=16000000 \\
    --log-file=$valgrindLogFile \\
    --fullpath-after=/ \\
    $bindir/uxdb.orig \\
    "\$@"
END
    close $fh;
}

sub write_settings_to_uxdb_conf
{
    my ($uxOptions, $uxConfigPath) = @_;
    open(my $fd, ">>", $uxConfigPath);

    foreach (@$uxOptions)
    {
      print $fd "$_\n";
    }

    close $fd;
}

# revert changes replace_uxdb() performed
sub revert_replace_uxdb
{
    if (-e catfile("$bindir", "uxdb.orig"))
    {
	print "wrapper exists, removing\n";
	print "moving $bindir/uxdb.orig to $bindir/uxdb\n";
	rename catfile("$bindir", "uxdb.orig"), catfile("$bindir", "uxdb")
	    or die "Could not move uxdb back";
    }
}

sub generate_hba
{
    my $nodename = shift;

    open(my $fh, ">", catfile($TMP_CHECKDIR, $nodename, "data", "ux_hba.conf"))
        or die "could not open ux_hba.conf";
    print $fh "host all         alice,bob localhost      md5\n";
    print $fh "host all         all       127.0.0.1/32 trust\n";
    print $fh "host all         all       ::1/128      trust\n";
    print $fh "host replication UXDB  localhost    trust\n";
    close $fh;
}

# always want to call initdb under normal uxdb, so revert from a
# partial run, even if we're now not using valgrind.
revert_replace_uxdb();

my $host = "localhost";
my $user = "UXDB";
my $dbname = "UXDB";

# n.b. previously this was on port 57640, which caused issues because that's in the
# ephemeral port range, it was sometimes in the TIME_WAIT state which prevented us from
# binding to it. 9060 is now used because it will never be used for client connections,
# and there don't appear to be any other applications on this port that developers are
# likely to be running.
my $mitmPort = 9060;

# Set some default configuration options
my $masterPort = 57636;

my $workerCount = 2;
my @workerHosts = ();
my @workerPorts = ();

if ( $conninfo )
{
    my %convals = split /=|\s/, $conninfo;
    if (exists $convals{user})
    {
        $user = $convals{user};
    }
    if (exists $convals{host})
    {
        $host = $convals{host};
    }
    if (exists $convals{port})
    {
        $masterPort = $convals{port};
    }
    if (exists $convals{dbname})
    {
        $dbname = $convals{dbname};
    }

    open my $in, '<', "bin/normalize.sed" or die "Cannot open normalize.sed file\n";
    open my $out, '>', "bin/normalize_modified.sed" or die "Cannot open normalize_modified.sed file\n";

    while ( <$in> )
    {
        print $out $_;
    }

    close $in;


    print $out "\n";
    print $out "s/\\bdbname=regression\\b/dbname=<db>/g\n";
    print $out "s/\\bdbname=$dbname\\b/dbname=<db>/g\n";
    print $out "s/\\b$user\\b/<user>/g\n";
    print $out "s/\\buxdb\\b/<user>/g\n";
    print $out "s/\\blocalhost\\b/<host>/g\n";
    print $out "s/\\b$host\\b/<host>/g\n";
    print $out "s/\\b576[0-9][0-9]\\b/xxxxx/g\n";
    print $out "s/", substr("$masterPort", 0, length("$masterPort")-2), "[0-9][0-9]/xxxxx/g\n";


    my $worker1host = `uxsql "$conninfo" -qtAX -c "SELECT nodename FROM ux_dist_node ORDER BY nodeid LIMIT 1;"`;
    my $worker1port = `uxsql "$conninfo" -qtAX -c "SELECT nodeport FROM ux_dist_node ORDER BY nodeid LIMIT 1;"`;
    my $worker2host = `uxsql "$conninfo" -qtAX -c "SELECT nodename FROM ux_dist_node ORDER BY nodeid OFFSET 1 LIMIT 1;"`;
    my $worker2port = `uxsql "$conninfo" -qtAX -c "SELECT nodeport FROM ux_dist_node ORDER BY nodeid OFFSET 1 LIMIT 1;"`;

    $worker1host =~ s/^\s+|\s+$//g;
    $worker1port =~ s/^\s+|\s+$//g;
    $worker2host =~ s/^\s+|\s+$//g;
    $worker2port =~ s/^\s+|\s+$//g;

    push(@workerPorts, $worker1port);
    push(@workerPorts, $worker2port);
    push(@workerHosts, $worker1host);
    push(@workerHosts, $worker2host);

    my $worker1hostReplaced = $worker1host;
    my $worker2hostReplaced = $worker2host;

    $worker1hostReplaced =~ s/\./\\\./g;
    $worker2hostReplaced =~ s/\./\\\./g;

    print $out "s/\\b$worker1hostReplaced\\b/<host>/g\n";
    print $out "s/\\b$worker2hostReplaced\\b/<host>/g\n";
}
else
{
    for (my $workerIndex = 1; $workerIndex <= $workerCount; $workerIndex++) {
        my $workerPort = $masterPort + $workerIndex;
        push(@workerPorts, $workerPort);
        push(@workerHosts, "localhost");
    }
    print "@workerPorts,@workerHosts\n";
}

my $followerCoordPort = 9070;
my @followerWorkerPorts = ();
for (my $workerIndex = 1; $workerIndex <= $workerCount; $workerIndex++) {
    my $workerPort = $followerCoordPort + $workerIndex;
    push(@followerWorkerPorts, $workerPort);
}

my @uxOptions = ();

# Uxdb options set for the tests
push(@uxOptions, "listen_addresses='${host}'");
push(@uxOptions, "fsync=off");
if (! $vanillatest)
{
    push(@uxOptions, "extra_float_digits=0");
}

my $sharedPreloadLibraries = "uxmpp";
#my $sharedPreloadLibraries = "UXMPP";

# check if ux_stat_statements extension is installed
# if it is add it to shared preload libraries
my $sharedir = `$uxConfig --sharedir`;
chomp $sharedir;
my $ux_stat_statements_control = catfile($sharedir, "extension", "ux_stat_statements.control");
if (-e $ux_stat_statements_control)
{
	$sharedPreloadLibraries .= ',ux_stat_statements';
}

# check if hll extension is installed
# if it is add it to shared preload libraries
my $hll_control = catfile($sharedir, "extension", "hll.control");
if (-e $hll_control)
{
  $sharedPreloadLibraries .= ',hll';
}
push(@uxOptions, "shared_preload_libraries='${sharedPreloadLibraries}'");

if ($vanillatest) {
    # use the default used in vanilla tests
    push(@uxOptions, "max_parallel_workers_per_gather=2");
}else {
    # Avoid parallelism to stabilize explain plans
    push(@uxOptions, "max_parallel_workers_per_gather=0");
}

# Help with debugging
push(@uxOptions, "log_error_verbosity = 'verbose'");

# Allow CREATE SUBSCRIPTION to work
push(@uxOptions, "wal_level='logical'");

# Faster logical replication status update so tests with logical replication
# run faster
push(@uxOptions, "wal_receiver_status_interval=0");

# Faster logical replication apply worker launch so tests with logical
# replication run faster. This is used in ApplyLauncherMain in
# src/backend/replication/logical/launcher.c.
push(@uxOptions, "wal_retrieve_retry_interval=250");

push(@uxOptions, "max_logical_replication_workers=50");
push(@uxOptions, "max_wal_senders=50");
push(@uxOptions, "max_worker_processes=50");

if ($majorversion >= "14") {
# disable compute_query_id so that we don't get Query Identifiers
# in explain outputs
    push(@uxOptions, "compute_query_id=off");

    # reduce test flappiness and different UX14 plans
    if (!$vanillatest) {
        push(@uxOptions, "enable_incremental_sort=off");
    }
}

# UXmpp options set for the tests
push(@uxOptions, "uxmpp.shard_count=4");
push(@uxOptions, "uxmpp.max_adaptive_executor_pool_size=4");
push(@uxOptions, "uxmpp.defer_shard_delete_interval=-1");
push(@uxOptions, "uxmpp.repartition_join_bucket_count_per_node=2");
push(@uxOptions, "uxmpp.sort_returning='on'");
push(@uxOptions, "uxmpp.shard_replication_factor=2");
push(@uxOptions, "uxmpp.node_connection_timeout=${connectionTimeout}");
push(@uxOptions, "uxmpp.explain_analyze_sort_method='taskId'");
push(@uxOptions, "uxmpp.enable_manual_changes_to_shards=on");
push(@uxOptions, "uxmpp.allow_unsafe_locks_from_workers=on");
push(@uxOptions, "uxmpp.stat_statements_track = 'all'");

# Some tests look at shards in ux_class, make sure we can usually see them:
push(@uxOptions, "uxmpp.show_shards_for_app_name_prefixes='ux_regress'");

# we disable slow start by default to encourage parallelism within tests
push(@uxOptions, "uxmpp.executor_slow_start_interval=0ms");

# we set some GUCs to not break uxdb vanilla tests
if($vanillatest)
{
    # we enable hiding the uxmpp dependent objects from ux meta class queries to not break uxdb vanilla test behaviour
    push(@uxOptions, "uxmpp.hide_uxmpp_dependent_objects=true");

    # we disable uxmpp related unwanted messages to not break uxdb vanilla test behaviour.
    push(@uxOptions, "uxmpp.enable_unsupported_feature_messages=false");

    # we disable some restrictions for local objects like local views to not break uxdb vanilla test behaviour.
    push(@uxOptions, "uxmpp.enforce_object_restrictions_for_local_objects=false");
}

if ($useMitmproxy)
{
  # make tests reproducible by never trying to negotiate ssl
  push(@uxOptions, "uxmpp.node_conninfo='sslmode=disable'");
  # The commands that we intercept are based on the the text based protocol.
  push(@uxOptions, "uxmpp.enable_binary_protocol='false'");
}
elsif ($followercluster)
{
  # follower clusters don't work well when automatically generating certificates as the
  # followers do not execute the extension creation sql scripts that trigger the creation
  # of certificates
  push(@uxOptions, "uxmpp.node_conninfo='sslmode=prefer'");
}

if ($useMitmproxy)
{
  if (! -e $TMP_CHECKDIR)
  {
    make_path($TMP_CHECKDIR) or die "could not create $TMP_CHECKDIR directory";
  }
  my $absoluteFifoPath = abs_path($mitmFifoPath);
  die 'abs_path returned empty string' unless ($absoluteFifoPath ne "");
  push(@uxOptions, "uxmpp.mitmfifo='$absoluteFifoPath'");
}

if ($followercluster)
{
  push(@uxOptions, "max_wal_senders=10");
  push(@uxOptions, "hot_standby=on");
  push(@uxOptions, "wal_level='replica'");
}


# disable automatic distributed deadlock detection during the isolation testing
# to make sure that we always get consistent test outputs. If we don't  manually
# (i.e., calling a UDF) detect the deadlocks, some sessions that do not participate
# in the deadlock may interleave with the deadlock detection, which results in non-
# consistent test outputs.
# since we have CREATE/DROP distributed tables very frequently, we also set
# shard_count to 4 to speed up the tests.
if($isolationtester)
{
   push(@uxOptions, "uxmpp.worker_min_messages='warning'");
   push(@uxOptions, "uxmpp.log_distributed_deadlock_detection=on");
   push(@uxOptions, "uxmpp.shard_count=4");
   push(@uxOptions, "uxmpp.metadata_sync_interval=1000");
   push(@uxOptions, "uxmpp.metadata_sync_retry_interval=100");
   push(@uxOptions, "client_min_messages='warning'"); # ux12 introduced notice showing during isolation tests
   push(@uxOptions, "uxmpp.running_under_isolation_test=true");

   # Disable all features of the maintenance daemon. Otherwise queries might
   # randomly show temporarily as "waiting..." because they are waiting for the
   # maintenance daemon.
   push(@uxOptions, "uxmpp.distributed_deadlock_detection_factor=-1");
   push(@uxOptions, "uxmpp.recover_2pc_interval=-1");
   push(@uxOptions, "uxmpp.enable_statistics_collection=false");
   push(@uxOptions, "uxmpp.defer_shard_delete_interval=-1");
   push(@uxOptions, "uxmpp.stat_statements_purge_interval=-1");
   push(@uxOptions, "uxmpp.background_task_queue_interval=-1");
}

# Add externally added options last, so they overwrite the default ones above
for my $option (@userUxOptions)
{
	push(@uxOptions, $option);
}

# define functions as signature->definition
%functions = ();
if (!$conninfo)
{
    %functions = ('fake_fdw_handler()', 'fdw_handler AS \'uxmpp\' LANGUAGE C STRICT;');
}
else
{
    # when running the tests on a cluster these will be created with run_command_on_workers
    # so extra single quotes are needed
    %functions = ('fake_fdw_handler()', 'fdw_handler AS \'\'uxmpp\'\' LANGUAGE C STRICT;');
}

#define fdws as name->handler name
%fdws = ('fake_fdw', 'fake_fdw_handler');

#define server_name->fdw
%fdwServers = ('fake_fdw_server', 'fake_fdw');

# Cleanup leftovers and prepare directories for the run
if (-e catfile($TMP_CHECKDIR, $TMP_BINDIR))
{
	remove_tree(catfile($TMP_CHECKDIR, $TMP_BINDIR)) or die "Could not remove $TMP_BINDIR directory";
}

if (-e catfile($TMP_CHECKDIR, $MASTERDIR))
{
	remove_tree(catfile($TMP_CHECKDIR, $MASTERDIR)) or die "Could not remove $MASTERDIR directory";
}

for my $port (@workerPorts)
{
	if (-e catfile($TMP_CHECKDIR, "worker.$port"))
	{
    		remove_tree(catfile($TMP_CHECKDIR, "worker.$port")) or die "Could not remove worker directory";
	}
}

if (-e catfile($TMP_CHECKDIR, $MASTER_FOLLOWERDIR))
{
	remove_tree(catfile($TMP_CHECKDIR, $MASTER_FOLLOWERDIR)) or die "Could not remove $MASTER_FOLLOWERDIR directory";
}

for my $port (@followerWorkerPorts)
{
	if (-e catfile($TMP_CHECKDIR, "follower.$port"))
	{
	    remove_tree(catfile($TMP_CHECKDIR, "follower.$port")) or die "Could not remove worker directory";
	}
}

for my $tablespace ("ts0", "ts1", "ts2")
{
	if (-e catfile($TMP_CHECKDIR, $tablespace))
	{
	    remove_tree(catfile($TMP_CHECKDIR, $tablespace)) or die "Could not remove tablespace directory";
	}
    system("mkdir", ("-p", catfile($TMP_CHECKDIR, $tablespace))) == 0
            or die "Could not create vanilla testtablespace dir.";
}


# Prepare directory in which 'uxsql' has some helpful variables for locating the workers
make_path(catfile($TMP_CHECKDIR, $TMP_BINDIR)) or die "Could not create $TMP_BINDIR directory $!\n";

my $uxsql_name = "uxsql";
if ($usingWindows)
{
	$uxsql_name = "uxsql.cmd";
}

sysopen my $fh, catfile($TMP_CHECKDIR, $TMP_BINDIR, $uxsql_name), O_CREAT|O_TRUNC|O_RDWR, 0700
	or die "Could not create uxsql wrapper";
if ($usingWindows)
{
    print $fh "\@echo off\n";
}
print $fh catfile($bindir, "uxsql")." ";
print $fh "--variable=MASTER_PORT=$masterPort ";
print $fh "--variable=worker_2_proxy_port=$mitmPort ";
print $fh "--variable=FOLLOWER_MASTER_PORT=$followerCoordPort ";
print $fh "--variable=default_user=$user ";
print $fh "--variable=SHOW_CONTEXT=always ";
print $fh "--variable=abs_srcdir=$uxmppAbsSrcdir ";
for my $workeroff (0 .. $#workerPorts)
{
	my $port = $workerPorts[$workeroff];
	print $fh "--variable=WORKER_".($workeroff+1)."_PORT=$port ";
}
for my $workeroff (0 .. $#workerHosts)
{
	my $host = $workerHosts[$workeroff];
	print $fh "--variable=WORKER_".($workeroff+1)."_HOST=\"$host\" ";
}
print $fh "--variable=MASTER_HOST=\"$host\" ";
print $fh "--variable=PUBLIC_WORKER_1_HOST=\"$publicWorker1Host\" ";
print $fh "--variable=PUBLIC_WORKER_2_HOST=\"$publicWorker2Host\" ";
for my $workeroff (0 .. $#followerWorkerPorts)
{
	my $port = $followerWorkerPorts[$workeroff];
	print $fh "--variable=FOLLOWER_WORKER_".($workeroff+1)."_PORT=$port ";
}

if ($usingWindows)
{
	print $fh "--variable=dev_null=\"/nul\" ";
	print $fh "--variable=temp_dir=\"%TEMP%\" ";
	print $fh "--variable=uxsql=\"".catfile($bindir, "uxsql")."\" ";
}
else
{
	print $fh "--variable=dev_null=\"/dev/null\" ";
	print $fh "--variable=temp_dir=\"/tmp/\" ";
	print $fh "--variable=uxsql=\"uxsql\" ";
}


if ($usingWindows)
{
	print $fh "%*\n"; # pass on the commandline arguments
}
else
{
	print $fh "\"\$@\"\n"; # pass on the commandline arguments
}
close $fh;


if (!$conninfo)
{
    make_path(catfile($TMP_CHECKDIR, $MASTERDIR, 'log')) or die "Could not create $MASTERDIR directory";
    for my $port (@workerPorts)
    {
        make_path(catfile($TMP_CHECKDIR, "worker.$port", "log"))
            or die "Could not create worker directory";
    }

    if ($followercluster)
    {
        make_path(catfile($TMP_CHECKDIR, $MASTER_FOLLOWERDIR, 'log')) or die "Could not create $MASTER_FOLLOWERDIR directory";
        for my $port (@followerWorkerPorts)
        {
            make_path(catfile($TMP_CHECKDIR, "follower.$port", "log"))
                or die "Could not create worker directory";
        }
    }

    # Create new data directories, copy workers for speed
    # --allow-group-access is used to ensure we set permissions on private keys
    # correctly
    system(catfile("$bindir", "initdb"), ("--nosync", "--allow-group-access", "-r", "compatible", "-U", $user, "--encoding", "UTF8", "-A trust", catfile($TMP_CHECKDIR, $MASTERDIR, "data"))) == 0
	or die "Could not create $MASTERDIR data directory";

	generate_hba("master");

    if ($usingWindows)
    {
        for my $port (@workerPorts)
        {
            system(catfile("$bindir", "initdb"), ("--nosync", "--allow-group-access", "--running-mode=compatible", "-U", $user, "--encoding", "UTF8", catfile($TMP_CHECKDIR, "worker.$port", "data"))) == 0
                or die "Could not create worker data directory";
			generate_hba("worker.$port");
        }
    }
    else
    {
        for my $port (@workerPorts)
        {
            system("cp", ("-a", catfile($TMP_CHECKDIR, $MASTERDIR, "data"), catfile($TMP_CHECKDIR, "worker.$port", "data"))) == 0
                or die "Could not create worker data directory";
        }
    }
}


# Routine to shutdown servers at failure/exit
sub ShutdownServers()
{
    if (!$conninfo && $serversAreShutdown eq "FALSE")
    {
        system(catfile("$bindir", "ux_ctl"),
               (@ux_ctl_args, 'stop', '-w', '-D', catfile($TMP_CHECKDIR, $MASTERDIR, 'data'))) == 0
            or warn "Could not shutdown worker server";

        for my $port (@workerPorts)
        {
            system(catfile("$bindir", "ux_ctl"),
                   (@ux_ctl_args, 'stop', '-w', '-D', catfile($TMP_CHECKDIR, "worker.$port", "data"))) == 0
                or warn "Could not shutdown worker server";
        }

        if ($followercluster)
        {
            system(catfile("$bindir", "ux_ctl"),
                   (@ux_ctl_args, 'stop', '-w', '-D', catfile($TMP_CHECKDIR, $MASTER_FOLLOWERDIR, 'data'))) == 0
                or warn "Could not shutdown worker server";

            for my $port (@followerWorkerPorts)
            {
                system(catfile("$bindir", "ux_ctl"),
                       (@ux_ctl_args, 'stop', '-w', '-D', catfile($TMP_CHECKDIR, "follower.$port", "data"))) == 0
                    or warn "Could not shutdown worker server";
            }
        }
        if ($mitmPid != 0)
        {
            # '-' means signal the process group, 2 is SIGINT
            kill(-2, $mitmPid) or warn "could not interrupt mitmdump";
        }
        $serversAreShutdown = "TRUE";
    }
}

# setup the signal handler before we fork
$SIG{CHLD} = sub {
 # If, for some reason, mitmproxy dies before we do, we should also die!
  while ((my $waitpid = waitpid(-1, WNOHANG)) > 0) {
    if ($mitmPid != 0 && $mitmPid == $waitpid) {
      die "aborting tests because mitmdump failed unexpectedly";
    }
  }
};

if ($useMitmproxy)
{
  if (! -e $mitmFifoPath)
  {
    mkfifo($mitmFifoPath, 0777) or die "could not create fifo";
  }

  if (! -p $mitmFifoPath)
  {
    die "a file already exists at $mitmFifoPath, delete it before trying again";
  }

  if ($Config{osname} eq "linux")
  {
    system("netstat --tcp -n | grep :$mitmPort");
  }
  else
  {
    system("netstat -p tcp -n | grep :$mitmPort");
  }

  if (system("lsof -i :$mitmPort") == 0) {
    die "cannot start mitmproxy because a process already exists on port $mitmPort";
  }

  my $childPid = fork();

  die("Failed to fork\n")
   unless (defined $childPid);

  die("No child process\n")
    if ($childPid < 0);

  $mitmPid = $childPid;

  if ($mitmPid eq 0) {
    print("forked, about to exec mitmdump\n");
    setuxrp(0,0); # we're about to spawn both a shell and a mitmdump, kill them as a group
    exec("mitmdump --rawtcp -p $mitmPort --mode reverse:localhost:57638 -s $regressdir/mitmscripts/fluent.py --set fifo=$mitmFifoPath --set flow_detail=0 --set termlog_verbosity=warn >proxy.output 2>&1");
    die 'could not start mitmdump';
  }
}

# Set signals to shutdown servers
$SIG{INT} = \&ShutdownServers;
$SIG{QUIT} = \&ShutdownServers;
$SIG{TERM} = \&ShutdownServers;
$SIG{__DIE__} = \&ShutdownServers;

# Shutdown servers on exit only if help option is not used
END
{
    if ($? != 1)
    {
        ShutdownServers();
    }

    # At the end of a run, replace redirected binary with original again
    if ($valgrind)
    {
        revert_replace_uxdb();
    }
}

# want to use valgrind, replace binary before starting server
if ($valgrind)
{
    replace_uxdb();
}


# Signal that servers should be shutdown
$serversAreShutdown = "FALSE";

# enable synchronous replication if needed
if ($followercluster)
{
    $synchronousReplication = "-c synchronous_standby_names='FIRST 1 (*)' -c synchronous_commit=remote_apply";
}

# Start servers
if (!$conninfo)
{
    write_settings_to_uxdb_conf(\@uxOptions, catfile($TMP_CHECKDIR, $MASTERDIR, "data/uxsinodb.conf"));
    if(system(catfile("$bindir", "ux_ctl"),
        (@ux_ctl_args, 'start', '-w',
            '-o', " -c port=$masterPort $synchronousReplication",
        '-D', catfile($TMP_CHECKDIR, $MASTERDIR, 'data'), '-l', catfile($TMP_CHECKDIR, $MASTERDIR, 'log', 'uxmaster.log'))) != 0)
    {
    system("tail", ("-n20", catfile($TMP_CHECKDIR, $MASTERDIR, "log", "uxmaster.log")));
    die "Could not start master server";
    }

    for my $port (@workerPorts)
    {
        write_settings_to_uxdb_conf(\@uxOptions, catfile($TMP_CHECKDIR, "worker.$port", "data/uxsinodb.conf"));
        if(system(catfile("$bindir", "ux_ctl"),
            (@ux_ctl_args, 'start', '-w',
                '-o', " -c port=$port $synchronousReplication",
                '-D', catfile($TMP_CHECKDIR, "worker.$port", "data"),
                '-l', catfile($TMP_CHECKDIR, "worker.$port", "log", "uxmaster.log"))) != 0)
        {
        system("tail", ("-n20", catfile($TMP_CHECKDIR, "worker.$port", "log", "uxmaster.log")));
        die "Could not start worker server";
        }
    }
}

# Setup the follower nodes
if ($followercluster)
{
    system(catfile("$bindir", "ux_basebackup"),
           ("-D", catfile($TMP_CHECKDIR, $MASTER_FOLLOWERDIR, "data"), "--host=$host", "--port=$masterPort",
            "--username=$user", "-R", "-X", "stream", "--no-sync")) == 0
      or die 'could not take basebackup';

    for my $offset (0 .. $#workerPorts)
    {
        my $workerPort = $workerPorts[$offset];
        my $followerPort = $followerWorkerPorts[$offset];
        system(catfile("$bindir", "ux_basebackup"),
               ("-D", catfile($TMP_CHECKDIR, "follower.$followerPort", "data"), "--host=$host", "--port=$workerPort",
                "--username=$user", "-R", "-X", "stream")) == 0
            or die "Could not take basebackup";
    }

    #system("rm", ("-f", catfile($TMP_CHECKDIR, $MASTER_FOLLOWERDIR, "data/uxmaster.pid")));
    write_settings_to_uxdb_conf(\@uxOptions, catfile($TMP_CHECKDIR, $MASTER_FOLLOWERDIR, "data/uxsinodb.conf"));
    if(system(catfile("$bindir", "ux_ctl"),
           (@ux_ctl_args, 'start', '-w',
            '-o', " -c port=$followerCoordPort",
           '-D', catfile($TMP_CHECKDIR, $MASTER_FOLLOWERDIR, 'data'), '-l', catfile($TMP_CHECKDIR, $MASTER_FOLLOWERDIR, 'log', 'uxmaster.log'))) != 0)
    {
      system("tail", ("-n20", catfile($TMP_CHECKDIR, $MASTER_FOLLOWERDIR, "log", "uxmaster.log")));
      die "Could not start master follower server";
    }

    for my $port (@followerWorkerPorts)
    {
        #system("rm", ("-f", catfile($TMP_CHECKDIR, "follower.$port", "data/uxmaster.pid")));
        write_settings_to_uxdb_conf(\@uxOptions, catfile($TMP_CHECKDIR, "follower.$port", "data/uxsinodb.conf"));
        if(system(catfile("$bindir", "ux_ctl"),
               (@ux_ctl_args, 'start', '-w',
                '-o', " -c port=$port",
                '-D', catfile($TMP_CHECKDIR, "follower.$port", "data"),
                '-l', catfile($TMP_CHECKDIR, "follower.$port", "log", "uxmaster.log"))) != 0)
        {
          system("tail", ("-n20", catfile($TMP_CHECKDIR, "follower.$port", "log", "uxmaster.log")));
          die "Could not start follower server";
        }
    }
}

###
# Create database, extensions, types, functions and fdws on the workers,
# ux_regress won't know to create them for us.
###
if (!$conninfo)
{
    for my $port (@workerPorts)
    {
        system(catfile($bindir, "uxsql"),
            ('-X', '-h', $host, '-p', $port, '-U', $user, "-d", "UXDB",
                '-c', "CREATE DATABASE REGRESSION;")) == 0
            or die "Could not create regression database on worker port $port.";

        my $firstLib = `uxsql -h "$host" -p "$port" -U "$user" -d "REGRESSION" -AXqt \\
                        -c "SHOW shared_preload_libraries;" | cut -d ',' -f1`;
        ($firstLib =~ m/^uxmpp$/)
            or die "Could not find uxmpp as first library in shared_preload_libraries on worker $port.";

        for my $extension (@extensions)
        {
            system(catfile($bindir, "uxsql"),
                ('-X', '-h', $host, '-p', $port, '-U', $user, "-d", "REGRESSION",
                    '-c', "CREATE EXTENSION IF NOT EXISTS $extension;")) == 0
                or die "Could not create extension $extension on worker port $port.";
        }

        foreach my $function (keys %functions)
        {
            system(catfile($bindir, "uxsql"),
                    ('-X', '-h', $host, '-p', $port, '-U', $user, "-d", "REGRESSION",
                    '-c', "CREATE FUNCTION $function RETURNS $functions{$function};")) == 0
                or die "Could not create FUNCTION $function on worker port $port";
        }

        foreach my $fdw (keys %fdws)
        {
            system(catfile($bindir, "uxsql"),
                    ('-X', '-h', $host, '-p', $port, '-U', $user, "-d", "REGRESSION",
                    '-c', "CREATE FOREIGN DATA WRAPPER $fdw HANDLER $fdws{$fdw};")) == 0
                or die "Could not create foreign data wrapper $fdw on worker port $port";
        }
    }
}
else
{
    my $uxmppFirstLibCount = `uxsql -h "$host" -p "$masterPort" -U "$user" -d "$dbname" -AXqt \\
                                -c "SELECT run_command_on_workers('SHOW shared_preload_libraries;');" \\
                                | cut -d ',' -f4 | grep -e '\"uxmpp' | wc -l`;
    ($workerCount == $uxmppFirstLibCount)
        or die "Could not find uxmpp as first library in shared_preload_libraries on workers.";

    for my $extension (@extensions)
    {
        system(catfile($bindir, "uxsql"),
                ('-X', '-h', $host, '-p', $masterPort, '-U', $user, "-d", $dbname,
                '-c', "SELECT run_command_on_workers('CREATE EXTENSION IF NOT EXISTS $extension;');")) == 0
            or die "Could not create extension $extension on workers";
    }
    foreach my $function (keys %functions)
    {
        system(catfile($bindir, "uxsql"),
                ('-X', '-h', $host, '-p', $masterPort, '-U', $user, "-d", $dbname,
                    '-c', "SELECT run_command_on_workers('CREATE FUNCTION $function RETURNS $functions{$function};');")) == 0
            or die "Could not create FUNCTION $function on workers.";
    }

    foreach my $fdw (keys %fdws)
    {
        system(catfile($bindir, "uxsql"),
                ('-X', '-h', $host, '-p', $masterPort, '-U', $user, "-d", $dbname,
                    '-c', "SELECT run_command_on_workers('CREATE FOREIGN DATA WRAPPER $fdw HANDLER $fdws{$fdw};');")) == 0
            or die "Could not create foreign data wrapper $fdw on workers.";
    }
}

# Prepare ux_regress arguments
my @arguments = (
    "--host", $host,
    '--port', $masterPort,
    '--user', $user,
    '--bindir', catfile($TMP_CHECKDIR, $TMP_BINDIR)
);

push(@arguments, "--running-mode-regress");
# Add load extension parameters to the argument list
for my $extension (@extensions)
{
    #push(@arguments, "--load-extension=UXMPP");
    #push(@arguments, "--load-extension=uxmpp");
    push(@arguments, "--load-extension=$extension");
}

# Append remaining ARGV arguments to ux_regress arguments
push(@arguments, @ARGV);

my $startTime = time();

my $exitcode = 0;

sub RunVanillaTests
{
    ###
    # We want to add is_uxmpp_depended_object function to the default db.
    # But without use-existing flag, ux_regress recreates the default db
    # after dropping it if exists. Thus, we set use-existing flag and
    # manually create the default db, uxmpp extension and is_uxmpp_depended_object
    # function. When use-existing flag is set, ux_regress does not drop
    # default db.
    ###

    $ENV{VANILLATEST} = "1";
    my $dbName = "REGRESSION";

    # create default db
    system(catfile($bindir, "uxsql"),
            ('-X', '-h', $host, '-p', $masterPort, '-U', $user, "-d", "UXDB",
                '-c', "CREATE DATABASE $dbName;")) == 0
            or die "Could not create $dbName database on master";

    # alter default db's lc_monetary to C
    system(catfile($bindir, "uxsql"),
            ('-X', '-h', $host, '-p', $masterPort, '-U', $user, "-d", $dbName,
                '-c', "ALTER DATABASE $dbName SET lc_monetary TO 'C';")) == 0
            or die "Could not create $dbName database on master";

    # create extension uxmpp
    system(catfile($bindir, "uxsql"),
            ('-X', '-h', $host, '-p', $masterPort, '-U', $user, "-d", $dbName,
                '-c', "CREATE EXTENSION uxmpp;")) == 0
            or die "Could not create uxmpp extension on master";

    # we do not want to expose that udf other than vanilla tests
    my $uxmpp_depended_object_def = "CREATE OR REPLACE FUNCTION
                                        ux_catalog.is_uxmpp_depended_object(oid,oid)
                                        RETURNS bool
                                        LANGUAGE C
                                        AS 'uxmpp', \$\$is_uxmpp_depended_object\$\$;";
    system(catfile($bindir, "uxsql"),
                    ('-X', '-h', $host, '-p', $masterPort, '-U', $user, "-d", $dbName,
                    '-c', $uxmpp_depended_object_def)) == 0
                or die "Could not create FUNCTION is_uxmpp_depended_object on master";

    # we need to set regress path to find test input files(sqls and schedule)
    # we need to add regress.so path to dlpath because some tests need to find that lib
    my $uxregressInputdir="";
    my $dlpath="";
    if (-f "$vanillaSchedule")
	{
	    $uxregressInputdir=catfile(dirname("$uxxsdir"), "regress");
        $dlpath=dirname("$uxxsdir")
	}
	else
	{
	    $uxregressInputdir=catfile("$uxdbSrcdir", "src", "test", "regress");
        $dlpath=$uxregressInputdir
	}

    # output dir
    my $uxregressOutputdir = "$uxmppAbsSrcdir/ux_vanilla_outputs/$majorversion";

    # prepare output and tablespace folder
    system("rm", ("-rf", "$uxregressOutputdir")) == 0
            or die "Could not remove vanilla output dir.";
    system("mkdir", ("-p", "$uxregressOutputdir/testtablespace")) == 0
            or die "Could not create vanilla testtablespace dir.";
    system("mkdir", ("-p", "$uxregressOutputdir/expected")) == 0
            or die "Could not create vanilla expected dir.";
    system("mkdir", ("-p", "$uxregressOutputdir/sql")) == 0
            or die "Could not create vanilla sql dir.";

    $exitcode = system("$plainRegress",
                        ("--dlpath", $dlpath),
                        ("--inputdir",  $uxregressInputdir),
                        ("--outputdir",  $uxregressOutputdir),
                        ("--schedule",  catfile("$uxregressInputdir", "parallel_schedule")),
                        ("--use-existing"),
                        ("--host","$host"),
                        ("--port","$masterPort"),
                        ("--user","$user"),
                        ("--dbname", "$dbName"));
}

if ($useMitmproxy) {
    my $tries = 0;
    until(system("lsof -i :$mitmPort") == 0) {
        if ($tries > 60) {
            die("waited for 60 seconds to start the mitmproxy, but it failed")
        }
        print("waiting: mitmproxy was not started yet\n");
        sleep(1);
        $tries++;
    }
}

# Finally run the tests
if ($vanillatest)
{
    RunVanillaTests();
}
elsif ($isolationtester)
{
    #push(@arguments, "--dbname=regression");
    push(@arguments, "--dbname=REGRESSION");
    $exitcode = system("$isolationRegress", @arguments)
}
else
{
    if ($conninfo)
    {
        push(@arguments, "--dbname=$dbname");
        push(@arguments, "--use-existing");
    }
    $exitcode = system("$plainRegress", @arguments);
    #print "HAHAHAHA:$plainRegress @arguments \n";
}

system ("copy_modified");
my $endTime = time();

if ($exitcode == 0) {
	print "Finished in ". ($endTime - $startTime)." seconds. \n";
	exit 0;
}
else {
	die "Failed in ". ($endTime - $startTime)." seconds. \n";

}

