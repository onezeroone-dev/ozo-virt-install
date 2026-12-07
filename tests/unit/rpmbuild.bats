#!/usr/bin/env bats
# ozo-rpmbuild.sh, run from a copy of the release files with no .git, with
# stub rpm, rpmlint and rpmbuild on PATH.

load test_helper

setup() {
    export CALLS="${BATS_TEST_TMPDIR}/calls.log"
    : > "${CALLS}"
    local bin="${BATS_TEST_TMPDIR}/bin"
    mkdir -p "${bin}"
    cat > "${bin}/rpm" <<'EOF'
#!/bin/bash
printf 'rpm %s\n' "$*" >> "${CALLS}"
case "$*" in
    "-E %{rhel}")    printf '%s\n' "${STUB_RHEL:-10}" ;;
    "-E %{?dist}")   printf '.el%s\n' "${STUB_RHEL:-10}" ;;
esac
exit 0
EOF
    cat > "${bin}/rpmlint" <<'EOF'
#!/bin/bash
printf 'rpmlint %s\n' "$*" >> "${CALLS}"
exit "${STUB_RPMLINT_RC:-0}"
EOF
    cat > "${bin}/rpmbuild" <<'EOF'
#!/bin/bash
printf 'rpmbuild %s\n' "$*" >> "${CALLS}"
exit 0
EOF
    chmod 0755 "${bin}"/*
    export PATH="${bin}:${PATH}"

    # A release tree: the tracked files only, no .git
    RELEASE="${BATS_TEST_TMPDIR}/ozo-virt-install-release"
    mkdir -p "${RELEASE}"
    cp "${REPO_ROOT}"/{ozo-rpmbuild.sh,ozo-virt-install.sh,ozo-virt-install.spec,ozo-virt-install-guest-example.conf,LICENSE,README.md,CHANGELOG.md} "${RELEASE}/"
    export OZO_RPMBUILD_TOPDIR="${BATS_TEST_TMPDIR}/rpmbuild"
    export TMPDIR="${BATS_TEST_TMPDIR}/tmp"
    mkdir -p "${TMPDIR}"
    VERSION="$(sed -n 's/^Version: *//p' "${REPO_ROOT}/ozo-virt-install.spec")"
}

@test "builds from a release tree without .git, from another directory" {
    cd "${BATS_TEST_TMPDIR}"
    run bash "${RELEASE}/ozo-rpmbuild.sh"
    assert_success
    run tar -tzf "${OZO_RPMBUILD_TOPDIR}/SOURCES/ozo-virt-install-${VERSION}.tar.gz"
    assert_success
    assert_line "ozo-virt-install-${VERSION}/ozo-virt-install.sh"
    assert_line "ozo-virt-install-${VERSION}/ozo-virt-install-guest-example.conf"
    assert_line "ozo-virt-install-${VERSION}/LICENSE"
    assert_line "ozo-virt-install-${VERSION}/README.md"
    assert_line "ozo-virt-install-${VERSION}/CHANGELOG.md"
    [[ -f "${OZO_RPMBUILD_TOPDIR}/SPECS/ozo-virt-install.spec" ]]
}

@test "ozo-rpmbuild.sh VERSION matches the spec Version" {
    grep -qx "VERSION=\"${VERSION}\"" "${REPO_ROOT}/ozo-rpmbuild.sh"
}

@test "the EL release comes from the build host: EL9 signs the .el9 RPM" {
    export STUB_RHEL=9
    run bash "${RELEASE}/ozo-rpmbuild.sh"
    assert_success
    assert_called "rpm --addsign ${OZO_RPMBUILD_TOPDIR}/RPMS/noarch/ozo-virt-install-${VERSION}-1.el9.noarch.rpm"
}

@test "EL10 signs the .el10 RPM" {
    run bash "${RELEASE}/ozo-rpmbuild.sh"
    assert_success
    assert_called "rpm --addsign ${OZO_RPMBUILD_TOPDIR}/RPMS/noarch/ozo-virt-install-${VERSION}-1.el10.noarch.rpm"
}

@test "rpmbuild is always told the build tree the script filled" {
    run bash "${RELEASE}/ozo-rpmbuild.sh"
    assert_success
    assert_called "rpmbuild --define _topdir ${OZO_RPMBUILD_TOPDIR} -bs ${OZO_RPMBUILD_TOPDIR}/SPECS/ozo-virt-install.spec"
    assert_called "rpmbuild --define _topdir ${OZO_RPMBUILD_TOPDIR} -bb ${OZO_RPMBUILD_TOPDIR}/SPECS/ozo-virt-install.spec"
}

@test "OZO_RPMBUILD_NOSIGN=1 skips signing" {
    export OZO_RPMBUILD_NOSIGN=1
    run bash "${RELEASE}/ozo-rpmbuild.sh"
    assert_success
    refute_called "--addsign"
}

@test "any other OZO_RPMBUILD_NOSIGN value still signs" {
    export OZO_RPMBUILD_NOSIGN=0
    run bash "${RELEASE}/ozo-rpmbuild.sh"
    assert_success
    assert_called "rpm --addsign ${OZO_RPMBUILD_TOPDIR}/RPMS/noarch/ozo-virt-install-${VERSION}-1.el10.noarch.rpm"
}

@test "an rpmlint error stops the build with exit 1" {
    export STUB_RPMLINT_RC=1
    run bash "${RELEASE}/ozo-rpmbuild.sh"
    assert_failure 1
    refute_called "rpmbuild --define"
    refute_called "--addsign"
}

@test "a missing file stops the build with exit 1" {
    rm "${RELEASE}/LICENSE"
    run bash "${RELEASE}/ozo-rpmbuild.sh"
    assert_failure 1
    assert_output --partial "missing"
    refute_called "rpmbuild --define"
}

@test "the staging directory is private and removed afterwards" {
    run bash "${RELEASE}/ozo-rpmbuild.sh"
    assert_success
    run find "${TMPDIR}" -mindepth 1
    assert_output ""
}

@test "the spec ships /usr/sbin/ozo-virt-install as a relative link to ozo-virt-install.sh" {
    # The package test (tests/integration/package-test.sh) checks the installed link
    local spec="${REPO_ROOT}/ozo-virt-install.spec"
    grep -qx 'ln -s ozo-virt-install.sh %{buildroot}%{_sbindir}/ozo-virt-install' "${spec}"
    grep -qx '%{_sbindir}/ozo-virt-install' "${spec}"
    # The .sh command is still packaged
    grep -qx '%attr(0700,root,root) %{_sbindir}/ozo-virt-install.sh' "${spec}"
}
