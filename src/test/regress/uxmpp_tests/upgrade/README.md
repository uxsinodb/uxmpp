# Upgrade Tests

## Uxdb Upgrade Test

Uxdb upgrade test is used for testing uxdb version upgrade with uxmpp installed.
Before running the script, make sure that:

-   You have downloaded uxmpp.
-   You have two different uxdb versions.
-   UXmpp is installed to both of the uxdb versions. For each uxdb version:

    -   In uxmpp source directory run:

    ```bash
      make clean
      ./configure UX_CONFIG=<your path to uxdb ux config>
      UX_CONFIG=<your path to uxdb ux config> make
      sudo UX_CONFIG=<your path to uxdb ux config> make install
    ```

    Make sure you do this for both uxdb versions, ux_config should be different for each uxdb version.

-   Install `pipenv` and run in `uxmpp/src/test/regress`:

```bash
    pipenv install
    pipenv shell
```

-   Finally run upgrade test in `uxmpp/src/test/regress`:

```bash
    pipenv run make check-ux-upgrade old-bindir=<old-bindir> new-bindir=<new-bindir>
```

To see full command list:

```bash
    pipenv run uxmpp_tests/upgrade/ux_upgrade_test.py -help
```

How the uxdb upgrade test works:

-   Temporary folder `tmp_upgrade` is created in `src/test/regress/`, if one exists it is removed first.
-   Database is initialized and uxmpp cluster is created(1 coordinator + 2 workers) with old uxdb.
-   `before_ux_upgrade_schedule` is run with `ux_regress`. This schedule sets up any
    objects and data that will be tested for preservation after the upgrade. It
-   `after_ux_upgrade_schedule` is run with `ux_regress` to verify that the output
    of those tests is the same before the upgrade as after.
-   `uxmpp_prepare_ux_upgrade` is run in coordinators and workers.
-   Old database is stopped.
-   A new database is initialized with new uxdb under `tmp_upgrade`.
-   Uxdb upgrade is performed.
-   New database is started in both coordinators and workers.
-   `uxmpp_finish_ux_upgrade` is run in coordinators and workers to finalize the upgrade step.
-   `after_ux_upgrade_schedule` is run with `ux_regress` to verify that the previously created tables, and data still exist. Router and realtime queries are used to verify this.

### Writing new UX upgrade tests

The main important thing is that we have `upgrade_{name}_before` and
`upgrade_{name}_after` tests. The `before` files are used to setup any objects
and data before the upgrade. The `after` tests shouldn't have any side effects
since they are run twice (once before and once after the upgrade).

Furthermore, anything that is basic UXmpp functionality should go in the
`upgrade_basic_before`/`upgrade_basic_after` tests. This test file is used
during UX upgrades and UXmpp upgrades. Any features that don't work in old UXmpp
versions should thus be added to their own file, because that file will then
only be run during UX versions.

## UXmpp Upgrade Test

UXmpp upgrade test is used for testing uxmpp version upgrades from specific version to master. The purpose of this test is to ensure that a newly made change does not result in unexpected upgrade errors.

Currently the uxmpp upgrade test assumes that:

-   You have uxmpp artifact tarballs, both for old version and master.

How the uxmpp upgrade test work:

-   The script takes `uxmpp-pre-tar` and `uxmpp-post-tar` which should contain uxmpp artifacts.
-   It installs the given uxmpp version from `uxmpp-pre-tar`.
-   It creates a uxmpp cluster(1 coordinator 2 workers).
-   It reports the initial versions.
-   It installs the checked out uxmpp version from `uxmpp-post-tar`.
-   It restarts the database and runs `ALTER EXTENSION uxmpp UPGRADE`.
-   It runs `after_uxmpp_upgrade` schedule to verify that the upgrade is successful.
-   It stops the cluster.

Note that when the version of uxmpp changes, we should update `MASTER_VERSION` with the new version of uxmpp otherwise that will be outdated and it will fail.

There is a target for uxmpp upgrade test. We run uxmpp upgrade tests both in normal mode and in mixed mode. In mixed mode, we don't upgrade one of the workers. `'uxmpp.enable_version_checks' : 'false'` is used to prevent uxmpp from giving an error for mixed mode.

To see full command list:

```bash
    pipenv run upgrade/uxmpp_upgrade_test.py -help
```

In order to run uxmpp upgrade tests locally you can use:

```bash
    pipenv run make check-uxmpp-upgrade-local uxmpp-old-version=v8.0.0
```

For mixed mode:

```bash
    pipenv run make check-uxmpp-upgrade-mixed-local uxmpp-old-version=v8.0.0
```
