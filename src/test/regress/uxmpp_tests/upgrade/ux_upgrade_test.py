#!/usr/bin/env python3

"""upgrade_test
Usage:
    upgrade_test --old-bindir=<old-bindir> --new-bindir=<new-bindir> --uxxsdir=<uxxsdir>

Options:
    --old-bindir=<old-bindir>              The old UXsinoDB executable directory(ex: '~/.uxenv/uxsql-10.4/bin')
    --new-bindir=<new-bindir>              The new UXsinoDB executable directory(ex: '~/.uxenv/uxsql-11.3/bin')
    --uxxsdir=<uxxsdir>           	       Path to the UXXS directory(ex: ~/.uxenv/src/uxsinodb-11.3)
"""

import sys, os

# https://stackoverflow.com/questions/14132789/relative-imports-for-the-billionth-time/14132912#14132912
sys.path.append(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from config import (
    UXUpgradeConfig,
    AFTER_UX_UPGRADE_SCHEDULE,
    BEFORE_UX_UPGRADE_SCHEDULE,
)
from docopt import docopt
import utils
from utils import USER
import atexit
import subprocess

import common


def uxmpp_prepare_ux_upgrade(ux_path, node_ports):
    for port in node_ports:
        utils.uxsql(ux_path, port, "SELECT uxmpp_prepare_ux_upgrade();")


def perform_uxdb_upgrade(
    old_bindir, new_bindir, old_datadir, new_datadir, node_names
):
    for node_name in node_names:
        base_new_data_path = os.path.abspath(new_datadir)
        base_old_data_path = os.path.abspath(old_datadir)
        with utils.cd(base_new_data_path):
            abs_new_data_path = os.path.join(base_new_data_path, node_name)
            abs_old_data_path = os.path.join(base_old_data_path, node_name)
            command = [
                os.path.join(new_bindir, "ux_upgrade"),
                "--username",
                USER,
                "--old-bindir",
                old_bindir,
                "--new-bindir",
                new_bindir,
                "--old-datadir",
                abs_old_data_path,
                "--new-datadir",
                abs_new_data_path,
            ]
            subprocess.run(command, check=True)


def uxmpp_finish_ux_upgrade(ux_path, node_ports):
    for port in node_ports:
        utils.uxsql(ux_path, port, "SELECT uxmpp_finish_ux_upgrade();")


def stop_all_databases(old_bindir, new_bindir, old_datadir, new_datadir, config):
    common.stop_databases(
        old_bindir, old_datadir, config.node_name_to_ports, config.name
    )
    common.stop_databases(
        new_bindir, new_datadir, config.node_name_to_ports, config.name
    )


def main(config):
    common.initialize_temp_dir(config.temp_dir)
    common.initialize_uxmpp_cluster(
        config.old_bindir, config.old_datadir, config.settings, config
    )
    common.run_ux_regress(
        config.old_bindir,
        config.ux_srcdir,
        config.coordinator_port(),
        BEFORE_UX_UPGRADE_SCHEDULE,
    )
    common.run_ux_regress(
        config.old_bindir,
        config.ux_srcdir,
        config.coordinator_port(),
        AFTER_UX_UPGRADE_SCHEDULE,
    )

    uxmpp_prepare_ux_upgrade(config.old_bindir, config.node_name_to_ports.values())
    # prepare should be idempotent, calling it a second time should never fail.
    uxmpp_prepare_ux_upgrade(config.old_bindir, config.node_name_to_ports.values())
    common.stop_databases(
        config.old_bindir, config.old_datadir, config.node_name_to_ports, config.name
    )

    common.initialize_db_for_cluster(
        config.new_bindir,
        config.new_datadir,
        config.settings,
        config.node_name_to_ports.keys(),
    )
    perform_uxdb_upgrade(
        config.old_bindir,
        config.new_bindir,
        config.old_datadir,
        config.new_datadir,
        config.node_name_to_ports.keys(),
    )
    common.start_databases(
        config.new_bindir, config.new_datadir, config.node_name_to_ports, config.name, {}
    )
    uxmpp_finish_ux_upgrade(config.new_bindir, config.node_name_to_ports.values())

    common.run_ux_regress(
        config.new_bindir,
        config.ux_srcdir,
        config.coordinator_port(),
        AFTER_UX_UPGRADE_SCHEDULE,
    )


if __name__ == "__main__":
    config = UXUpgradeConfig(docopt(__doc__, version="upgrade_test"))
    atexit.register(
        stop_all_databases,
        config.old_bindir,
        config.new_bindir,
        config.old_datadir,
        config.new_datadir,
        config,
    )
    main(config)
