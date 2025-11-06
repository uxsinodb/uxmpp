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

import utils

from docopt import docopt

from config import (
    UXmppUpgradeConfig, NODE_PORTS, COORDINATOR_NAME, UXMPP_VERSION_SQL, MASTER_VERSION,
    NODE_NAMES, USER, WORKER1PORT, MASTER, HOME,
    AFTER_UXMPP_UPGRADE_COORD_SCHEDULE, BEFORE_UXMPP_UPGRADE_COORD_SCHEDULE,
    MIXED_AFTER_UXMPP_UPGRADE_SCHEDULE, MIXED_BEFORE_UXMPP_UPGRADE_SCHEDULE
)

import upgrade_common as common


def main(config):
    install_uxmpp(config.pre_tar_path)
    common.initialize_temp_dir(config.temp_dir)
    common.initialize_uxmpp_cluster(
        config.bindir, config.datadir, config.settings)

    report_initial_version(config)
    before_upgrade_schedule = get_before_upgrade_schedule(config.mixed_mode)
    run_test_on_coordinator(config, before_upgrade_schedule)
    remove_uxmpp(config.pre_tar_path)
    install_uxmpp(config.post_tar_path)

    restart_databases(config.bindir, config.datadir, config.mixed_mode)
    run_alter_uxmpp(config.bindir, config.mixed_mode)
    verify_upgrade(config, config.mixed_mode)

    after_upgrade_schedule = get_after_upgrade_schedule(config.mixed_mode)
    run_test_on_coordinator(config, after_upgrade_schedule)
    remove_uxmpp(config.post_tar_path)


def install_uxmpp(tar_path):
    with utils.cd('/'):
        subprocess.call(['tar', 'xvf', tar_path])


def report_initial_version(config):
    for port in NODE_PORTS.values():
        actual_uxmpp_version = get_actual_uxmpp_version(config.bindir, port)
        print("port:{} uxmpp version {}".format(port, actual_uxmpp_version))


def get_version_number(version):
    return re.findall('\d+.\d+', version)[0]


def get_actual_uxmpp_version(ux_path, port):
    uxmpp_version = utils.uxsql(ux_path, port, UXMPP_VERSION_SQL)
    uxmpp_version = uxmpp_version.decode('utf-8')
    return get_version_number(uxmpp_version)


def run_test_on_coordinator(config, schedule):
    common.run_ux_regress(config.bindir, config.ux_srcdir,
                          NODE_PORTS[COORDINATOR_NAME], schedule)


def remove_uxmpp(tar_path):
    with utils.cd('/'):
        remove_tar_files(tar_path)


def remove_tar_files(tar_path):
    ps = subprocess.Popen(('tar', 'tf', tar_path), stdout=subprocess.PIPE)
    output = subprocess.check_output(('xargs', 'rm', '-v'), stdin=ps.stdout)
    ps.wait()


def restart_databases(ux_path, rel_data_path, mixed_mode):
    for node_name in NODE_NAMES:
        if mixed_mode and NODE_PORTS[node_name] == WORKER1PORT:
            continue
        abs_data_path = os.path.abspath(os.path.join(rel_data_path, node_name))
        restart_database(
            ux_path=ux_path, abs_data_path=abs_data_path, node_name=node_name)


def restart_database(ux_path, abs_data_path, node_name):
    command = [
        os.path.join(ux_path, 'ux_ctl'), 'restart',
        '--uxdata', abs_data_path,
        '-U', USER,
        '-o', '-p {}'.format(NODE_PORTS[node_name]),
        '--log', os.path.join(abs_data_path, 'logfile_' + node_name)
    ]
    subprocess.call(command)


def run_alter_uxmpp(ux_path, mixed_mode):
    for port in NODE_PORTS.values():
        if mixed_mode and port == WORKER1PORT:
            continue
        utils.uxsql(ux_path, port, "ALTER EXTENSION uxmpp UPDATE;")


def verify_upgrade(config, mixed_mode):
    for port in NODE_PORTS.values():
        actual_uxmpp_version = get_actual_uxmpp_version(config.bindir, port)
        expected_uxmpp_version = MASTER_VERSION
        if expected_uxmpp_version != actual_uxmpp_version and not (mixed_mode and port == WORKER1PORT):
            print("port: {} uxmpp version {} expected {}".format(
                port, actual_uxmpp_version, expected_uxmpp_version))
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
    return arguments['--uxmpp-old-version']


def generate_uxmpp_tarballs(uxmpp_version):
    tmp_dir = 'tmp_uxmpp_tarballs'
    uxmpp_old_tarpath = os.path.abspath(os.path.join(
        tmp_dir, 'install-uxmpp{}.tar'.ux_format(uxmpp_version)))
    uxmpp_new_tarpath = os.path.abspath(os.path.join(tmp_dir, 'install-uxmppmaster.tar'))

    common.initialize_temp_dir_if_not_exists(tmp_dir)
    local_script_path = os.path.abspath('upgrade/generate_uxmpp_tarballs.sh')
    with utils.cd(tmp_dir):
        subprocess.check_call([
            local_script_path, uxmpp_version
        ])

    return [uxmpp_old_tarpath, uxmpp_new_tarpath]

if __name__ == '__main__':
    args = docopt(__doc__, version='uxmpp_upgrade_test')
    if IsRunningOnLocalMachine(args):
        uxmpp_tarball_paths = generate_uxmpp_tarballs(
            args['--uxmpp-old-version'])
        args['--uxmpp-pre-tar'] = uxmpp_tarball_paths[0]
        args['--uxmpp-post-tar'] = uxmpp_tarball_paths[1]
    config = UXmppUpgradeConfig(args)
    atexit.register(common.stop_databases, config.bindir, config.datadir)
    main(config)
