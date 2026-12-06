#!/bin/bash
# Script Name: ozo-rpmbuild.sh
# Description: Builds, lints and signs the ozo-virt-install RPM on an EL build host.
# Usage      : bash ozo-rpmbuild.sh   (from the repository tree or an extracted release tarball)
# Copyright  : Copyright (C) 2023-2026 Andy Lievertz
# License    : GNU General Public License, version 2 only (GPL-2.0-only). This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License version 2 as published by the Free Software Foundation. It is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the LICENSE file or https://www.gnu.org/licenses/old-licenses/gpl-2.0.html for details.
# SPDX-License-Identifier: GPL-2.0-only
# Environment: optional, and unset on the build hosts: OZO_RPMBUILD_TOPDIR, the build tree to use instead of /srv/rpmbuild (passed to rpmbuild as _topdir); OZO_RPMBUILD_NOSIGN=1 skips signing (for test builds).
# Exit codes : 0 success; non-zero on any failure.

set -euo pipefail

# Set variables
NAME="ozo-virt-install"
VERSION="1.1.0"
ARCH="noarch"
PKRELE="1"
TOPDIR="${OZO_RPMBUILD_TOPDIR:-/srv/rpmbuild}"
SOURCESDIR="${TOPDIR}/SOURCES"
SPECSDIR="${TOPDIR}/SPECS"
RPMSDIR="${TOPDIR}/RPMS"
SPECFILE="${NAME}.spec"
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

# Pass the build tree to rpmbuild only when it was overridden, so the build hosts' own macros are used as before
RPMBUILD_OPTS=()
# Determine if the build tree was overridden
if [[ -n "${OZO_RPMBUILD_TOPDIR:-}" ]]
then
    # Build tree was overridden; pass it
    RPMBUILD_OPTS=(--define "_topdir ${TOPDIR}")
fi

# Iterate over the assets to check that every one is present
for ASSET in "${ASSETS[@]}" "${SPECFILE}"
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

# Lint the spec, then build the source RPM and the RPM
echo "Building ${NAME} ${VERSION}-${PKRELE}${DIST} for EL${OSRELE}"
rpmlint "${SPECPATH}"
rpmbuild "${RPMBUILD_OPTS[@]}" -bs "${SPECPATH}"
rpmbuild "${RPMBUILD_OPTS[@]}" -bb "${SPECPATH}"

# Determine if this is a test build that skips signing
if [[ "${OZO_RPMBUILD_NOSIGN:-0}" == "1" ]]
then
    # Test build; report and do not sign
    echo "OZO_RPMBUILD_NOSIGN=1: not signing ${RPMPATH}"
else
    # Not a test build; sign the RPM
    rpm --addsign "${RPMPATH}"
fi
