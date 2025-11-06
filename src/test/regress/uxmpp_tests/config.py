from os.path import expanduser
import random
import socket
from contextlib import closing
import os
import threading
import common
import inspect

COORDINATOR_NAME = "coordinator"
WORKER1 = "worker1"
WORKER2 = "worker2"

REGULAR_USER_NAME = "regularuser"
SUPER_USER_NAME = "uxdb"

ARBITRARY_SCHEDULE_NAMES = [
    "create_schedule",
    "sql_schedule",
    "sql_base_schedule",
    "uxdb_schedule",
]

BEFORE_UX_UPGRADE_SCHEDULE = "./before_ux_upgrade_schedule"
AFTER_UX_UPGRADE_SCHEDULE = "./after_ux_upgrade_schedule"

CREATE_SCHEDULE = "./create_schedule"
UXDB_SCHEDULE = "./uxdb_schedule"
SQL_SCHEDULE = "./sql_schedule"
SQL_BASE_SCHEDULE = "./sql_base_schedule"

AFTER_UXMPP_UPGRADE_COORD_SCHEDULE = "./after_uxmpp_upgrade_coord_schedule"
BEFORE_UXMPP_UPGRADE_COORD_SCHEDULE = "./before_uxmpp_upgrade_coord_schedule"
MIXED_BEFORE_UXMPP_UPGRADE_SCHEDULE = "./mixed_before_uxmpp_upgrade_schedule"
MIXED_AFTER_UXMPP_UPGRADE_SCHEDULE = "./mixed_after_uxmpp_upgrade_schedule"

UXMPP_ARBITRARY_TEST_DIR = "./tmp_uxmpp_test"

MASTER = "master"
# This should be updated when uxmpp version changes
MASTER_VERSION = "11.2"

HOME = expanduser("~")


UXMPP_VERSION_SQL = "SELECT extversion FROM ux_extension WHERE extname = 'uxmpp';"


# this is out of ephemeral port range for many systems hence
# it is a lower change that it will conflict with "in-use" ports
next_port = 10200

# ephemeral port start on many linux systems
PORT_UPPER = 32768

port_lock = threading.Lock()


def should_include_config(class_name):

    if inspect.isclass(class_name) and issubclass(class_name, UXmppDefaultClusterConfig):
        return True
    return False


def find_free_port():
    global next_port
    with port_lock:
        while next_port < PORT_UPPER:
            with closing(socket.socket(socket.AF_INET, socket.SOCK_STREAM)) as s:
                try:
                    s.bind(("localhost", next_port))
                    port = next_port
                    next_port += 1
                    return port
                except:
                    next_port += 1
    # we couldn't find a port
    raise Exception("Couldn't find a port to use")


class NewInitCaller(type):
    def __call__(cls, *args, **kwargs):
        obj = type.__call__(cls, *args, **kwargs)
        obj.post_init()
        return obj


class UXmppBaseClusterConfig(object, metaclass=NewInitCaller):
    def __init__(self, arguments):
        if "--bindir" in arguments:
            self.bindir = arguments["--bindir"]
        self.ux_srcdir = arguments["--uxxsdir"]
        self.temp_dir = UXMPP_ARBITRARY_TEST_DIR
        self.worker_amount = 2
        self.user = REGULAR_USER_NAME
        self.is_mx = True
        self.is_uxmpp = True
        self.name = type(self).__name__
        self.settings = {
            "shared_preload_libraries": "uxmpp",
            "log_error_verbosity": "terse",
            "fsync": False,
            "uxmpp.node_conninfo": "sslmode=prefer",
            "uxmpp.enable_repartition_joins": True,
            "uxmpp.repartition_join_bucket_count_per_node": 2,
            "uxmpp.log_distributed_deadlock_detection": True,
            "max_connections": 1200,
        }
        self.new_settings = {}
        self.add_coordinator_to_metadata = False
        self.env_variables = {}
        self.skip_tests = []

    def post_init(self):
        self._init_node_name_ports()

        self.datadir = self.temp_dir + "/data"
        self.datadir += self.name
        self.input_dir = self.datadir
        self.output_dir = self.datadir
        self.output_file = os.path.join(self.datadir, "run.out")
        if self.worker_amount > 0:
            self.chosen_random_worker_port = self.random_worker_port()
        self.settings.update(self.new_settings)

    def coordinator_port(self):
        return self.node_name_to_ports[COORDINATOR_NAME]

    def setup_steps(self):
        pass

    def random_worker_port(self):
        return random.choice(self.worker_ports)

    def random_port(self):
        return random.choice(list(self.node_name_to_ports.values()))

    def _init_node_name_ports(self):
        self.node_name_to_ports = {}
        self.worker_ports = []
        cur_port = self._get_and_update_next_port()
        self.node_name_to_ports[COORDINATOR_NAME] = cur_port
        for i in range(self.worker_amount):
            cur_port = self._get_and_update_next_port()
            cur_worker_name = "worker{}".format(i)
            self.node_name_to_ports[cur_worker_name] = cur_port
            self.worker_ports.append(cur_port)

    def _get_and_update_next_port(self):
        if hasattr(self, "fixed_port"):
            next_port = self.fixed_port
            self.fixed_port += 1
            return next_port
        return find_free_port()


class UXmppDefaultClusterConfig(UXmppBaseClusterConfig):
    def __init__(self, arguments):
        super().__init__(arguments)
        new_settings = {
            "client_min_messages": "WARNING",
            "uxmpp.sort_returning": True,
            "uxmpp.use_uxmpp_managed_tables": True,
        }
        self.settings.update(new_settings)
        self.add_coordinator_to_metadata = True
        self.skip_tests = [
            # Alter Table statement cannot be run from an arbitrary node so this test will fail
            "arbitrary_configs_alter_table_add_constraint_without_name_create", "arbitrary_configs_alter_table_add_constraint_without_name"]


class UXmppUpgradeConfig(UXmppBaseClusterConfig):
    def __init__(self, arguments):
        super().__init__(arguments)
        self.pre_tar_path = arguments["--uxmpp-pre-tar"]
        self.post_tar_path = arguments["--uxmpp-post-tar"]
        self.temp_dir = "./tmp_uxmpp_upgrade"
        self.new_settings = {"uxmpp.enable_version_checks": "false"}
        self.user = SUPER_USER_NAME
        self.mixed_mode = arguments["--mixed"]
        self.fixed_port = 57635


class UxdbConfig(UXmppDefaultClusterConfig):
    def __init__(self, arguments):
        super().__init__(arguments)
        self.worker_amount = 0
        self.is_uxmpp = False
        self.new_settings = {
            "uxmpp.use_uxmpp_managed_tables": False,
        }
        self.skip_tests = ["nested_execution",
            # Alter Table statement cannot be run from an arbitrary node so this test will fail
            "arbitrary_configs_alter_table_add_constraint_without_name_create", "arbitrary_configs_alter_table_add_constraint_without_name"]

class UXmppSingleNodeClusterConfig(UXmppDefaultClusterConfig):
    def __init__(self, arguments):
        super().__init__(arguments)
        self.worker_amount = 0

    def setup_steps(self):
        common.coordinator_should_haveshards(self.bindir, self.coordinator_port())


class UXmppSingleWorkerClusterConfig(UXmppDefaultClusterConfig):
    def __init__(self, arguments):
        super().__init__(arguments)
        self.worker_amount = 1


class UXmppSuperUserDefaultClusterConfig(UXmppDefaultClusterConfig):
    def __init__(self, arguments):
        super().__init__(arguments)
        self.user = SUPER_USER_NAME


class UXmppThreeWorkersManyShardsClusterConfig(UXmppDefaultClusterConfig):
    def __init__(self, arguments):
        super().__init__(arguments)
        self.new_settings = {"uxmpp.shard_count": 191}
        self.worker_amount = 3

    def setup_steps(self):
        common.coordinator_should_haveshards(self.bindir, self.coordinator_port())


class UXmppSmallSharedPoolSizeConfig(UXmppDefaultClusterConfig):
    def __init__(self, arguments):
        super().__init__(arguments)
        self.new_settings = {
             "uxmpp.local_shared_pool_size": 5,
            "uxmpp.max_shared_pool_size": 5,
        }


class UXmppSmallExecutorPoolSizeConfig(UXmppDefaultClusterConfig):
    def __init__(self, arguments):
        super().__init__(arguments)
        self.new_settings = {
            "uxmpp.max_adaptive_executor_pool_size": 2,
        }


class UXmppSequentialExecutionConfig(UXmppDefaultClusterConfig):
    def __init__(self, arguments):
        super().__init__(arguments)
        self.new_settings = {
            "uxmpp.multi_shard_modify_mode": "sequential",
        }


class UXmppCacheManyConnectionsConfig(UXmppDefaultClusterConfig):
    def __init__(self, arguments):
        super().__init__(arguments)
        self.new_settings = {
            "uxmpp.max_cached_conns_per_worker": 4,
        }


class UXmppUnusualExecutorConfig(UXmppDefaultClusterConfig):
    def __init__(self, arguments):
        super().__init__(arguments)
        self.new_settings = {
            "uxmpp.max_adaptive_executor_pool_size": 7,
            "uxmpp.executor_slow_start_interval": 1,
            "uxmpp.prevent_incomplete_connection_establishment": False,
            "uxmpp.enable_cost_based_connection_establishment": False,
            "uxmpp.max_cached_connection_lifetime": "10ms",
            # https://github.com/uxmppdata/uxmpp/issues/5345
            # "uxmpp.force_max_query_parallelization": "on",
            "uxmpp.enable_binary_protocol": False,
            "uxmpp.local_table_join_policy": "prefer-distributed",
        }

        # this setting does not necessarily need to be here
        # could go any other test
        self.env_variables = {'UXAPPNAME' : 'test_app'}


class UXmppSmallCopyBuffersConfig(UXmppDefaultClusterConfig):
    def __init__(self, arguments):
        super().__init__(arguments)
        self.new_settings = {
            "uxmpp.copy_switchover_threshold": "1B",
            "uxmpp.local_copy_flush_threshold": "1B",
            "uxmpp.remote_copy_flush_threshold": "1B",
        }


class UXmppUnusualQuerySettingsConfig(UXmppDefaultClusterConfig):
    def __init__(self, arguments):
        super().__init__(arguments)
        self.new_settings = {
            "uxmpp.use_uxmpp_managed_tables": False,
            "uxmpp.task_assignment_policy": "first-replica",
            "uxmpp.enable_fast_path_router_planner": False,
            "uxmpp.enable_local_execution": False,
            "uxmpp.enable_single_hash_repartition_joins": True,
            "uxmpp.recover_2pc_interval": "1s",
            "uxmpp.remote_task_check_interval": "1ms",
            "uxmpp.values_materialization_threshold": "0",
        }

        self.skip_tests = [
            # Creating a reference table from a table referred to by a fk
            # requires the table with the fk to be converted to a uxmpp_local_table.
            # As of c11, there is no way to do that through remote execution so this test
            # will fail
            "arbitrary_configs_truncate_cascade_create", "arbitrary_configs_truncate_cascade",
             # Alter Table statement cannot be run from an arbitrary node so this test will fail
            "arbitrary_configs_alter_table_add_constraint_without_name_create", "arbitrary_configs_alter_table_add_constraint_without_name"]

class UXmppSingleNodeSingleShardClusterConfig(UXmppDefaultClusterConfig):
    def __init__(self, arguments):
        super().__init__(arguments)
        self.worker_amount = 0
        self.new_settings = {"uxmpp.shard_count": 1}

    def setup_steps(self):
        common.coordinator_should_haveshards(self.bindir, self.coordinator_port())


class UXmppShardReplicationFactorClusterConfig(UXmppDefaultClusterConfig):
    def __init__(self, arguments):
        super().__init__(arguments)
        self.new_settings = {"uxmpp.shard_replication_factor": 2}
        self.skip_tests = [
            # uxmpp does not support foreign keys in distributed tables
            # when uxmpp.shard_replication_factor >= 2
            "arbitrary_configs_truncate_partition_create", "arbitrary_configs_truncate_partition",
            # uxmpp does not support modifying a partition when
            # uxmpp.shard_replication_factor >= 2
            "arbitrary_configs_truncate_cascade_create", "arbitrary_configs_truncate_cascade",
            # uxmpp does not support colocating functions with distributed tables when
            # uxmpp.shard_replication_factor >= 2
            "function_create", "functions",
             # Alter Table statement cannot be run from an arbitrary node so this test will fail
            "arbitrary_configs_alter_table_add_constraint_without_name_create", "arbitrary_configs_alter_table_add_constraint_without_name"]


class UXmppSingleShardClusterConfig(UXmppDefaultClusterConfig):
    def __init__(self, arguments):
        super().__init__(arguments)
        self.new_settings = {"uxmpp.shard_count": 1}


class UXmppNonMxClusterConfig(UXmppDefaultClusterConfig):
    def __init__(self, arguments):
        super().__init__(arguments)
        self.is_mx = False
        # uxmpp does not support distributed functions
        # when metadata is not synced
        self.skip_tests = ["function_create", "functions", "nested_execution"]


class UXUpgradeConfig(UXmppBaseClusterConfig):
    def __init__(self, arguments):
        super().__init__(arguments)
        self.old_bindir = arguments["--old-bindir"]
        self.new_bindir = arguments["--new-bindir"]
        self.temp_dir = "./tmp_upgrade"
        self.old_datadir = self.temp_dir + "/oldData"
        self.new_datadir = self.temp_dir + "/newData"
        self.user = SUPER_USER_NAME
        self.add_coordinator_to_metadata = True
