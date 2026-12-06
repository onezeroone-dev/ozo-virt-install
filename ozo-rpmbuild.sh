#!/bin/bash
# Script Name: ozo-rpmbuild.sh
# Description: Builds, lints and signs the ozo-virt-install RPM on an EL build host.
# Usage      : bash ozo-rpmbuild.sh   (from the repository tree or an extracted release tarball)
# Copyright  : Copyright (C) 2023-2026 Andy Lievertz
# License    : GNU General Public License, version 2 only (GPL-2.0-only). This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License version 2 as published by the Free Software Foundation. It is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the LICENSE file or https://www.gnu.org/licenses/old-licenses/gpl-2.0.html for details.
# SPDX-License-Identifier: GPL-2.0-only
#
# Optional environment variables (both unset on the build hosts):
#   OZO_RPMBUILD_TOPDIR : build tree to use instead of /srv/rpmbuild (passed to rpmbuild as _topdir)
#   OZO_RPMBUILD_NOSIGN : set to 1 to skip signing (for test builds)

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
# The files that go into the source tarball, relative to this script's directory
ASSETS=(ozo-virt-install.sh ozo-virt-install-guest-example.conf LICENSE README.md CHANGELOG.md)
# The directory this script is in (the repository tree or the extracted release)
SRCDIR="$(cd "$(dirname "$0")" && pwd)"

# Determine the EL release and dist tag of this build host at runtime
OSRELE="$(rpm -E '%{rhel}')"
if [[ ! "${OSRELE}" =~ ^[0-9]+$ ]]
then
    echo "ozo-rpmbuild.sh: cannot determine the EL release (rpm -E %{rhel} gave '${OSRELE}')." >&2
    exit 1
fi
DIST="$(rpm -E '%{?dist}')"
RPMPATH="${RPMSDIR}/${ARCH}/${NAME}-${VERSION}-${PKRELE}${DIST}.${ARCH}.rpm"

# Pass the build tree to rpmbuild only when it was overridden, so the build hosts' own macros are used as before
RPMBUILD_OPTS=()
if [[ -n "${OZO_RPMBUILD_TOPDIR:-}" ]]
then
    RPMBUILD_OPTS=(--define "_topdir ${TOPDIR}")
fi

# Check that every asset is present
for ASSET in "${ASSETS[@]}" "${SPECFILE}"
do
    if [[ ! -f "${SRCDIR}/${ASSET}" ]]
    then
        echo "ozo-rpmbuild.sh: missing ${SRCDIR}/${ASSET}." >&2
        exit 1
    fi
done

# Create a private temporary directory (removed on exit)
STAGEDIR="$(mktemp -d "${TMPDIR:-/var/tmp}/${NAME}-build.XXXXXXXX")"
trap 'rm -rf -- "${STAGEDIR}"' EXIT
mkdir -p -- "${STAGEDIR}/${NAME}-${VERSION}" "${SOURCESDIR}" "${SPECSDIR}"

# Copy in file assets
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

# Sign the RPM, unless this is a test build
if [[ "${OZO_RPMBUILD_NOSIGN:-0}" == "1" ]]
then
    echo "OZO_RPMBUILD_NOSIGN=1: not signing ${RPMPATH}"
else
    rpm --addsign "${RPMPATH}"
fi
