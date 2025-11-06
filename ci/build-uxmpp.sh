#!/bin/bash

# make bash behave
set -euo pipefail
IFS=$'\n\t'

# shellcheck disable=SC1091
source ci/ci_helpers.sh

# read ux major version, error if not provided
UX_MAJOR=${UX_MAJOR:?please provide the uxdb major version}

# get codename from release file
. /etc/os-release
codename=${VERSION#*(}
codename=${codename%)*}

# get project from argument
project="${CIRCLE_PROJECT_REPONAME}"

# we'll do everything with absolute paths
basedir="$(pwd)"

# get the project and clear out the git repo (reduce workspace size
rm -rf "${basedir}/.git"

build_ext() {
  ux_major="$1"

  builddir="${basedir}/build-${ux_major}"
  echo "Beginning build of ${project} for UXsinoDB ${ux_major}..." >&2

  # do everything in a subdirectory to avoid clutter in current directory
  mkdir -p "${builddir}" && cd "${builddir}"

  CFLAGS=-Werror "${basedir}/configure" UX_CONFIG="/usr/lib/uxsinodb/${ux_major}/bin/ux_config" --enable-coverage --with-security-flags

  installdir="${builddir}/install"
  make -j$(nproc) && mkdir -p "${installdir}" && { make DESTDIR="${installdir}" install-all || make DESTDIR="${installdir}" install ; }

  cd "${installdir}" && find . -type f -print > "${builddir}/files.lst"
  tar cvf "${basedir}/install-${ux_major}.tar" `cat ${builddir}/files.lst`

  cd "${builddir}" && rm -rf install files.lst && make clean
}

build_ext "${UX_MAJOR}"
