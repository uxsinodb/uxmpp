#!/usr/bin/env python3

"""uxmpp_upgrade_test
Usage:
    uxmpp_upgrade_test [options] --bindir=<bindir> --uxxsdir=<uxxsdir> [--uxmpp-old-version=<uxmpp-old-version>]

Options:
    --bindir=<bindir>                       The UXsinoDB executable directory(ex: '~/.uxenv/uxsql-11.3/bin')
    --uxmpp-pre-tar=<uxmpp-pre-tar>         Tarball with the uxmpp artifacts to use as the base version to upgrade from
    --uxmpp-post-tar=<uxmpp-post-tar>       Tarball with the uxmpp artifacts to use as the new version to upgrade to
    --uxxsdir=<uxxsdir>           	        Path to the UXXS directory(ex: ~/.uxenv/src/uxsinodb-11.3)
    --uxmpp-old-version=<uxmpp-old-version> UXmpp old version for local run(ex v8.0.0)
    --mixed                                 Run the verification phase with one node not upgraded.
"""

import subprocess
import atexit
import os
import re
import sys

# https://stackoverflow.com/questions/14132789/relative-imports-for-the-billionth-time/14132912#14132912
sys.path.append(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import utils
from utils import USER

from docopt import docopt

from config import (
    UXmppUpgradeConfig,
    UXMPP_VERSION_SQL,
    MASTER_VERSION,
    AFTER_UXMPP_UPGRADE_COORD_SCHEDULE,
    BEFORE_UXMPP_UPGRADE_COORD_SCHEDULE,
    MIXED_AFTER_UXMPP_UPGRADE_SCHEDULE,
    MIXED_BEFORE_UXMPP_UPGRADE_SCHEDULE,
)

import common


def main(config):
    install_uxmpp(config.pre_tar_path)
    common.initialize_temp_dir(config.temp_dir)
    common.initialize_uxmpp_cluster(
        config.bindir, config.datadir, config.settings, config
    )

    report_initial_version(config)
    before_upgrade_schedule = get_before_upgrade_schedule(config.mixed_mode)
    run_test_on_coordinator(config, before_upgrade_schedule)
    remove_uxmpp(config.pre_tar_path)
    install_uxmpp(config.post_tar_path)

    restart_databases(config.bindir, config.datadir, config.mixed_mode, config)
    run_alter_uxmpp(config.bindir, config.mixed_mode, config)
    verify_upgrade(config, config.mixed_mode, config.node_name_to_ports.values())

    after_upgrade_schedule = get_after_upgrade_schedule(config.mixed_mode)
    run_test_on_coordinator(config, after_upgrade_schedule)
    remove_uxmpp(config.post_tar_path)


def install_uxmpp(tar_path):
    with utils.cd("/"):
        subprocess.run(["tar", "xvf", tar_path], check=True)


def report_initial_version(config):
    for port in config.node_name_to_ports.values():
        actual_uxmpp_version = get_actual_uxmpp_version(config.bindir, port)
        print("port:{} uxmpp version {}".format(port, actual_uxmpp_version))


def get_version_number(version):
    return re.findall(r"\d+.\d+", version)[0]


def get_actual_uxmpp_version(ux_path, port):
    uxmpp_version = utils.uxsql_capture(ux_path, port, UXMPP_VERSION_SQL)
    uxmpp_version = uxmpp_version.decode("utf-8")
    return get_version_number(uxmpp_version)


def run_test_on_coordinator(config, schedule):
    common.run_ux_regress(
        config.bindir, config.ux_srcdir, config.coordinator_port(), schedule
    )


def remove_uxmpp(tar_path):
    with utils.cd("/"):
        remove_tar_files(tar_path)


def remove_tar_files(tar_path):
    ps = subprocess.Popen(("tar", "tf", tar_path), stdout=subprocess.PIPE)
    output = subprocess.check_output(("xargs", "rm", "-v"), stdin=ps.stdout)
    ps.wait()


def restart_databases(ux_path, rel_data_path, mixed_mode, config):
    for node_name in config.node_name_to_ports.keys():
        if (
            mixed_mode
            and config.node_name_to_ports[node_name] == config.chosen_random_worker_port
        ):
            continue
        abs_data_path = os.path.abspath(os.path.join(rel_data_path, node_name))
        restart_database(
            ux_path=ux_path,
            abs_data_path=abs_data_path,
            node_name=node_name,
            node_ports=config.node_name_to_ports,
            logfile_prefix=config.name,
        )


def restart_database(ux_path, abs_data_path, node_name, node_ports, logfile_prefix):
    command = [
        os.path.join(ux_path, "ux_ctl"),
        "restart",
        "--uxdata",
        abs_data_path,
        "-U",
        USER,
        "-o",
        "-p {}".format(node_ports[node_name]),
        "--log",
        os.path.join(abs_data_path, common.logfile_name(logfile_prefix, node_name)),
    ]
    subprocess.run(command, check=True)


def run_alter_uxmpp(ux_path, mixed_mode, config):
    for port in config.node_name_to_ports.values():
        if mixed_mode and port == config.chosen_random_worker_port:
            continue
        utils.uxsql(ux_path, port, "ALTER EXTENSION uxmpp UPDATE;")


def verify_upgrade(config, mixed_mode, node_ports):
    for port in node_ports:
        actual_uxmpp_version = get_actual_uxmpp_version(config.bindir, port)
        expected_uxmpp_version = MASTER_VERSION
        if expected_uxmpp_version != actual_uxmpp_version and not (
            mixed_mode and port == config.chosen_random_worker_port
        ):
            print(
                "port: {} uxmpp version {} expected {}".format(
                    port, actual_uxmpp_version, expected_uxmpp_version
                )
            )
            sys.exit(1)
        else:
            print("port:{} uxmpp version {}".format(port, actual_uxmpp_version))


def get_before_upgrade_schedule(mixed_mode):
    if mixed_mode:
        return MIXED_BEFORE_UXMPP_UPGRADE_SCHEDULE
    else:
        return BEFORE_UXMPP_UPGRADE_COORD_SCHEDULE


def get_after_upgrade_schedule(mixed_mode):
    if mixed_mode:
        return MIXED_AFTER_UXMPP_UPGRADE_SCHEDULE
    else:
        return AFTER_UXMPP_UPGRADE_COORD_SCHEDULE


# IsRunningOnLocalMachine returns true if the upgrade test is run on
# local machine, in which case the old uxmpp version will be installed
# and it will be upgraded to the current code.
def IsRunningOnLocalMachine(arguments):
    return arguments["--uxmpp-old-version"]


def generate_uxmpp_tarballs(uxmpp_version):
    tmp_dir = "tmp_uxmpp_tarballs"
    uxmpp_old_tarpath = os.path.abspath(
        os.path.join(tmp_dir, "install-uxmpp{}.tar".format(uxmpp_version))
    )
    uxmpp_new_tarpath = os.path.abspath(
        os.path.join(tmp_dir, "install-uxmppmaster.tar")
    )

    common.initialize_temp_dir_if_not_exists(tmp_dir)
    dirpath = os.path.dirname(os.path.realpath(__file__))
    local_script_path = os.path.join(dirpath, "generate_uxmpp_tarballs.sh")
    with utils.cd(tmp_dir):
        subprocess.check_call([local_script_path, uxmpp_version])

    return [uxmpp_old_tarpath, uxmpp_new_tarpath]


if __name__ == "__main__":
    args = docopt(__doc__, version="uxmpp_upgrade_test")
    if IsRunningOnLocalMachine(args):
        uxmpp_tarball_paths = generate_uxmpp_tarballs(args["--uxmpp-old-version"])
        args["--uxmpp-pre-tar"] = uxmpp_tarball_paths[0]
        args["--uxmpp-post-tar"] = uxmpp_tarball_paths[1]
    config = UXmppUpgradeConfig(args)
    atexit.register(
        common.stop_databases,
        config.bindir,
        config.datadir,
        config.node_name_to_ports,
        config.name,
    )
    main(config)
