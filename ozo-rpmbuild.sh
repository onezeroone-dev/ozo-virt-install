#!/bin/bash
# Script Name: ozo-rpmbuild.sh
# Description: Builds, lints (the spec, and the RPM with the filters in ozo-virt-install.rpmlintrc) and signs the ozo-virt-install RPM on an EL build host.
# Usage      : bash ozo-rpmbuild.sh   (from the repository tree or an extracted release tarball)
# Copyright  : Copyright (C) 2023-2026 Andy Lievertz
# License    : GNU General Public License, version 2 only (GPL-2.0-only). This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License version 2 as published by the Free Software Foundation. It is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the LICENSE file or https://www.gnu.org/licenses/old-licenses/gpl-2.0.html for details.
# SPDX-License-Identifier: GPL-2.0-only
# Environment: for test builds only, and unset on the build hosts: OZO_RPMBUILD_TOPDIR, the rpmbuild tree to use instead of /srv/rpmbuild (always passed to rpmbuild as %_topdir, so the build uses the tree this script filled); OZO_RPMBUILD_NOSIGN=1 skips "rpm --addsign" (unsigned test build).
# Exit codes : 0 success; non-zero on any failure.

set -euo pipefail

# Set variables
NAME="ozo-virt-install"
VERSION="2.0.1"
ARCH="noarch"
PKRELE="1"
TOPDIR="${OZO_RPMBUILD_TOPDIR:-/srv/rpmbuild}"
SOURCESDIR="${TOPDIR}/SOURCES"
SPECSDIR="${TOPDIR}/SPECS"
RPMSDIR="${TOPDIR}/RPMS"
SPECFILE="${NAME}.spec"
RPMLINTRC="${NAME}.rpmlintrc"
SPECPATH="${SPECSDIR}/${SPECFILE}"
TARPATH="${SOURCESDIR}/${NAME}-${VERSION}.tar.gz"
# Set the files that go into the source tarball, relative to this script's directory
ASSETS=(ozo-virt-install.sh ozo-virt-install-guest-example.conf LICENSE README.md CHANGELOG.md)
# Set the directory this script is in (the repository tree or the extracted release)
SRCDIR="$(cd "$(dirname "$0")" && pwd)"

# Find the EL release of this build host at run time
OSRELE="$(rpm -E '%{rhel}')"
# Determine if the EL release is not a number
if [[ ! "${OSRELE}" =~ ^[0-9]+$ ]]
then
    # Not an Enterprise Linux build host; report and exit
    echo "ozo-rpmbuild.sh: cannot determine the EL release (rpm -E %{rhel} gave '${OSRELE}')." >&2
    exit 1
fi
# Find the dist tag and set the path of the binary RPM
DIST="$(rpm -E '%{?dist}')"
RPMPATH="${RPMSDIR}/${ARCH}/${NAME}-${VERSION}-${PKRELE}${DIST}.${ARCH}.rpm"

# Always tell rpmbuild which tree to use, so it builds in the tree this script fills (the build hosts' ~/.rpmmacros sets the same /srv/rpmbuild)
RPMBUILD_OPTS=(--define "_topdir ${TOPDIR}")

# Iterate over the assets to check that every one is present
for ASSET in "${ASSETS[@]}" "${SPECFILE}" "${RPMLINTRC}"
do
    # Determine if the asset is missing
    if [[ ! -f "${SRCDIR}/${ASSET}" ]]
    then
        # Asset is missing; report and exit
        echo "ozo-rpmbuild.sh: missing ${SRCDIR}/${ASSET}." >&2
        exit 1
    fi
done

# Create a private temporary directory (removed on exit)
STAGEDIR="$(mktemp -d "${TMPDIR:-/var/tmp}/${NAME}-build.XXXXXXXX")"
trap 'rm -rf -- "${STAGEDIR}"' EXIT
mkdir -p -- "${STAGEDIR}/${NAME}-${VERSION}" "${SOURCESDIR}" "${SPECSDIR}"

# Iterate over the assets to copy them in
for ASSET in "${ASSETS[@]}"
do
    cp -- "${SRCDIR}/${ASSET}" "${STAGEDIR}/${NAME}-${VERSION}/"
done

# Create a gzipped tarball in SOURCES, replacing any earlier one
rm -f -- "${TARPATH}"
tar -czvf "${TARPATH}" -C "${STAGEDIR}" "${NAME}-${VERSION}"

# Copy the spec file to SPECS, replacing any earlier one
rm -f -- "${SPECPATH}"
cp -- "${SRCDIR}/${SPECFILE}" "${SPECPATH}"

# Set the rpmlint options with the filters in ozo-virt-install.rpmlintrc; tell rpmlint 2.x (EL10) not to report filters it does not use (1.x on EL9 has no such option and does not report them)
RPMLINTOPTS=(--file "${SRCDIR}/${RPMLINTRC}")
# Determine if rpmlint supports --ignore-unused-rpmlintrc
if rpmlint --help 2>&1 | grep -q -- '--ignore-unused-rpmlintrc'
then
    # Option is supported; add it
    RPMLINTOPTS+=(--ignore-unused-rpmlintrc)
fi

# Lint the spec, build the source RPM and the RPM, then lint the RPM (directory modes exist only there)
echo "Building ${NAME} ${VERSION}-${PKRELE}${DIST} for EL${OSRELE}"
rpmlint "${SPECPATH}"
rpmbuild "${RPMBUILD_OPTS[@]}" -bs "${SPECPATH}"
rpmbuild "${RPMBUILD_OPTS[@]}" -bb "${SPECPATH}"
rpmlint "${RPMLINTOPTS[@]}" "${RPMPATH}"

# Determine if this is a test build that skips signing
if [[ "${OZO_RPMBUILD_NOSIGN:-0}" == "1" ]]
then
    # Test build; report and do not sign
    echo "OZO_RPMBUILD_NOSIGN=1: not signing ${RPMPATH}"
else
    # Not a test build; sign the RPM
    rpm --addsign "${RPMPATH}"
fi
