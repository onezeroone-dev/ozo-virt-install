#!/bin/bash
# Package test: build, lint, install, upgrade and remove the ozo-virt-install
# RPM in throwaway AlmaLinux 9 and 10 containers (podman).
#
# Usage (on a host with podman, for example the OZO Linux Lab AlmaLinux VM):
#   OZO_VI_INTEGRATION=1 bash tests/integration/package-test.sh [OLD_TREE]
# OLD_TREE is an extracted earlier release (for example 1.0.1) to upgrade
# from; without it the upgrade step is skipped. Set OZO_VI_IMAGES to choose
# the images (default "almalinux:9 almalinux:10"). Exit 0 if every check
# passes, 1 otherwise.
#
# Inside the container the script is called again with --in-container.
#
# The new RPM is built in a tree with a group-writable default ACL as a
# regression test: the ACL overrides rpmbuild's umask 022, so 0775 doc and
# licence directories like those in 2.0.0 fail rpmlint and the mode checks.

set -euo pipefail

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

check() {
    # check DESCRIPTION COMMAND...: run COMMAND, report, and fail on error
    local what="$1"
    shift
    if "$@"
    then
        echo "ok: ${what}"
    else
        fail "${what}"
    fi
}

in_container() {
    local new="/src/new" old="/src/old" top="/root/rpmbuild" newrpm oldrpm conf
    local dist rhel
    # rpmlint is in EPEL on EL10
    dnf -y -q install epel-release > /dev/null
    dnf -y -q install rpm-build rpmlint tar gzip acl > /dev/null
    rhel="$(rpm -E '%{rhel}')"
    dist="$(rpm -E '%{?dist}')"
    echo "== EL${rhel} (${dist})"

    # Build the new package with the real build script (unsigned), in a tree
    # with a group-writable default ACL like the build hosts' /srv/rpmbuild
    cp -a "${new}" /root/new
    mkdir -p "${top}"
    setfacl -d -m u::rwx,g::rwx,o::rx "${top}"
    if ! OZO_RPMBUILD_TOPDIR="${top}" OZO_RPMBUILD_NOSIGN=1 bash /root/new/ozo-rpmbuild.sh > /root/build.log 2>&1
    then
        cat /root/build.log
        fail "ozo-rpmbuild.sh builds on EL${rhel}"
    fi
    echo "ok: ozo-rpmbuild.sh builds on EL${rhel}"
    grep -E '^(W|E): |rpmlint|errors' /root/build.log || true
    newrpm="$(find "${top}/RPMS/noarch" -name "ozo-virt-install-*${dist}.noarch.rpm" | sort -V | tail -1)"
    # rpmlint: no errors except the deliberate root-only modes (script 0700,
    # configuration directory 0750), which earlier releases also had
    local lint
    lint="$(rpmlint "${newrpm}" "${top}"/SRPMS/ozo-virt-install-*.src.rpm 2>&1)" || true
    echo "${lint}"
    check "rpmlint: no unexpected errors"         sh -c '! grep ": E: " | grep -vE "E: (non-standard-dir-perm /etc/ozo-virt-install.conf.d 750|non-readable /usr/sbin/ozo-virt-install.sh 700|non-standard-executable-perm /usr/sbin/ozo-virt-install.sh 700)$"' <<< "${lint}"

    conf=/etc/ozo-virt-install.conf.d
    if [[ -d "${old}" ]]
    then
        # Build the old release with its own spec (its build script has fixed paths and signs)
        local oldver
        oldver="$(sed -n 's/^Version: *//p' "${old}/ozo-virt-install.spec")"
        mkdir -p /root/oldtop/SOURCES /root/oldsrc/"ozo-virt-install-${oldver}"
        cp "${old}/ozo-virt-install.sh" "${old}/ozo-virt-install-guest-example.conf" /root/oldsrc/"ozo-virt-install-${oldver}/"
        tar -czf "/root/oldtop/SOURCES/ozo-virt-install-${oldver}.tar.gz" -C /root/oldsrc "ozo-virt-install-${oldver}"
        rpmbuild -bb --define "_topdir /root/oldtop" "${old}/ozo-virt-install.spec" > /dev/null 2>&1 \
            || fail "building the old release ${oldver}"
        oldrpm="$(find /root/oldtop/RPMS/noarch -name "ozo-virt-install-*.noarch.rpm" | head -1)"

        check "install old ${oldver}" dnf -y -q --setopt=install_weak_deps=False install "${oldrpm}"
        echo '# edited in place by the operator' >> "${conf}/ozo-virt-install-guest-example.conf"
        printf 'VM_HOSTNAME="mine"\n' > "${conf}/mine.conf"
        check "upgrade to the new package" dnf -y -q --setopt=install_weak_deps=False install "${newrpm}"
        check "upgrade kept the edited example" grep -q 'edited in place' "${conf}/ozo-virt-install-guest-example.conf"
        check "upgrade wrote the new example as .rpmnew" test -f "${conf}/ozo-virt-install-guest-example.conf.rpmnew"
        check "upgrade kept the operator's own guest config" grep -q mine "${conf}/mine.conf"
        check "the command name is unchanged" test -x /usr/sbin/ozo-virt-install.sh
        check "upgrade added the ozo-virt-install link" test "$(readlink /usr/sbin/ozo-virt-install)" = ozo-virt-install.sh
        # The new script's header names the version in the new spec (read, not hard-coded, so a renumbering needs no test edit)
        local newver
        newver="$(sed -n 's/^Version: *//p' /root/new/ozo-virt-install.spec)"
        check "the new script is installed (version ${newver})" grep -qx "# Version    : ${newver}" /usr/sbin/ozo-virt-install.sh
        check "dependencies were pulled in" rpm -q virt-install libvirt-client util-linux qemu-img
        check "documentation directory is 0755 root:root after the upgrade" \
            test "$(stat -c '%a:%U:%G' /usr/share/doc/ozo-virt-install)" = 755:root:root
        check "licence directory is 0755 root:root after the upgrade" \
            test "$(stat -c '%a:%U:%G' /usr/share/licenses/ozo-virt-install)" = 755:root:root
        check "erase" dnf -y -q remove ozo-virt-install
        check "erase kept the operator's own guest config" test -f "${conf}/mine.conf"
        check "erase saved the edited example as .rpmsave" test -f "${conf}/ozo-virt-install-guest-example.conf.rpmsave"
        check "erase removed the script" test ! -e /usr/sbin/ozo-virt-install.sh
        check "erase removed the link" test ! -L /usr/sbin/ozo-virt-install
        rm -rf "${conf}"
    fi

    # Fresh install and clean removal
    check "fresh install" dnf -y -q --setopt=install_weak_deps=False install "${newrpm}"
    check "script mode 0700" test "$(stat -c '%a' /usr/sbin/ozo-virt-install.sh)" = 700
    check "config directory owned by the package, mode 0750" \
        test "$(rpm -qf "${conf}")" = "$(rpm -q ozo-virt-install)" -a "$(stat -c '%a' "${conf}")" = 750
    check "example is %config(noreplace)" sh -c "rpm -qc ozo-virt-install | grep -qx ${conf}/ozo-virt-install-guest-example.conf"
    check "LICENSE is packaged as %license" sh -c "rpm -qL ozo-virt-install | grep -q LICENSE"
    check "documentation directory is 0755 root:root" \
        test "$(stat -c '%a:%U:%G' /usr/share/doc/ozo-virt-install)" = 755:root:root
    check "licence directory is 0755 root:root" \
        test "$(stat -c '%a:%U:%G' /usr/share/licenses/ozo-virt-install)" = 755:root:root
    check "rpm -V passes" rpm -V ozo-virt-install
    # Run with no arguments: must fail with exit 1 and the usage message
    local rc=0 out
    out="$(/usr/sbin/ozo-virt-install.sh 2>&1)" || rc=$?
    check "no-argument run exits 1" test "${rc}" = 1
    check "no-argument run prints the usage" grep -q 'Please specify a configuration file' <<< "${out}"
    # The command without .sh: a relative link, owned by the package, that runs the same script
    check "/usr/sbin/ozo-virt-install is a relative link to ozo-virt-install.sh" \
        test -L /usr/sbin/ozo-virt-install -a "$(readlink /usr/sbin/ozo-virt-install)" = ozo-virt-install.sh
    check "the link is owned by the package" test "$(rpm -qf /usr/sbin/ozo-virt-install)" = "$(rpm -q ozo-virt-install)"
    rc=0
    out="$(/usr/sbin/ozo-virt-install 2>&1)" || rc=$?
    check "no-argument run through the link exits 1" test "${rc}" = 1
    check "no-argument run through the link prints the usage" grep -q 'Please specify a configuration file' <<< "${out}"
    check "clean erase" dnf -y -q remove ozo-virt-install
    check "erase removed the link" test ! -L /usr/sbin/ozo-virt-install
    check "erase removed the config directory" test ! -e "${conf}"
    echo "== EL${rhel}: all package checks passed"
}

main() {
    if [[ "${1:-}" == "--in-container" ]]
    then
        in_container
        return
    fi
    [[ "${OZO_VI_INTEGRATION:-0}" == 1 ]] || { echo "Set OZO_VI_INTEGRATION=1 to run the package test." >&2; return 1; }
    command -v podman > /dev/null || fail "podman is required"
    local here old="${1:-}" image rc=0
    here="$(cd "$(dirname "$0")/../.." && pwd)"
    local -a mounts=(-v "${here}:/src/new:ro,Z")
    if [[ -n "${old}" ]]
    then
        mounts+=(-v "$(cd "${old}" && pwd):/src/old:ro,Z")
    fi
    for image in ${OZO_VI_IMAGES:-almalinux:9 almalinux:10}
    do
        podman run --rm "${mounts[@]}" "docker.io/library/${image}" \
            bash /src/new/tests/integration/package-test.sh --in-container || rc=1
    done
    return "${rc}"
}

main "$@"
