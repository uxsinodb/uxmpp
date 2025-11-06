#!/bin/bash

set -euxo pipefail

uxmpp_old_version=$1

base="$(pwd)"

install_uxmpp_and_tar() {
    # do everything in a subdirectory to avoid clutter in current directory
    mkdir -p "${builddir}" && cd "${builddir}"

    "${uxmpp_dir}/configure" --without-libcurl

    installdir="${builddir}/install"
    make "-j$(nproc)" && mkdir -p "${installdir}" && make DESTDIR="${installdir}" install

    cd "${installdir}" && find . -type f -print >"${builddir}/files.lst"

    tar cvf "${basedir}/install-uxmpp${uxmpp_version}.tar" $(cat "${builddir}"/files.lst)
    mv "${basedir}/install-uxmpp${uxmpp_version}.tar" "${base}/install-uxmpp${uxmpp_version}.tar"

    cd "${builddir}" && rm -rf install files.lst && make clean
}

build_current() {
    uxmpp_version="$1"
    basedir="${base}/${uxmpp_version}"

    mkdir -p "${basedir}"
    uxmpp_repo=$(git rev-parse --show-toplevel)

    cd "$uxmpp_repo" && cp -R . /tmp/uxmpp_copy
    # https://stackoverflow.com/questions/957928/is-there-a-way-to-get-the-git-root-directory-in-one-command
    mv /tmp/uxmpp_copy "${basedir}/uxmpp_${uxmpp_version}"
    builddir="${basedir}/build"
    cd "${basedir}"

    uxmpp_dir=${basedir}/uxmpp_$uxmpp_version

    make -C "${uxmpp_dir}" clean
    cd "${uxmpp_dir}"
    ./configure --without-libcurl

    install_uxmpp_and_tar
}

build_ext() {
    uxmpp_version="$1"
    basedir="${base}/${uxmpp_version}"

    mkdir -p "${basedir}"
    cd "${basedir}"
    uxmpp_dir=${basedir}/uxmpp_$uxmpp_version
    git clone --branch "$uxmpp_version" https://github.com/uxmppdata/uxmpp.git --depth 1 uxmpp_"$uxmpp_version"
    builddir="${basedir}/build"

    install_uxmpp_and_tar
}

build_current "master"
build_ext "${uxmpp_old_version}"
