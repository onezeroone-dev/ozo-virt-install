# Shared setup for the ozo-virt-install unit tests.
#
# Every test runs the real script with stub versions of virt-install, virsh,
# systemctl, logger, id, lsblk and stat placed first on PATH, so no KVM host,
# libvirt, block device or root is needed. The stubs record each call in
# "${CALLS}", one line per call, and behave according to the STUB_* variables
# below.
#
# Domains that "exist" are listed one per line in "${DOMAINS}"; the virsh
# stub reads it and the virt-install stub can add to it.
#
# The script's block-device check (ozo-virt-install-is-block-device) is
# replaced by a test version that accepts only "${BLOCKDEV}": a regular file
# under the test's temporary directory, so no real device node is involved.
# "${SCRIPT}" is a small runner that sources the script (which runs its main
# function only when executed), swaps that function and
# ozo-virt-install-images-dir (so qcow2 disk files live in "${IMAGES}", a
# temporary directory, instead of /var/lib/libvirt/images; the runner reads
# it from OZO_VI_TEST_IMAGES) and calls
# ozo-virt-install-main. qemu-img and losetup are stubbed as well.
#
# Optional settings:
#   OZO_VI_UNDER_TEST     another copy of ozo-virt-install.sh to test, for
#                         example 1.0.1, to check that a test fails on the
#                         old code. Default: the script in this repo.
#   OZO_VI_TEST_BLOCKDEV  a real block device node to use as VM_DISK instead
#                         of the fake one. Needed for copies of the script
#                         without ozo-virt-install-is-block-device (1.0.1 and
#                         earlier). The stubs still stand in for lsblk and
#                         virsh, so the device itself is not touched.

bats_load_library bats-support
bats_load_library bats-assert

# REPO_ROOT and SCRIPT_UNDER_TEST are used by the .bats files that load this
# helper; ozo_common_setup sets SCRIPT (the runner).
REPO_ROOT="$(cd "${BATS_TEST_DIRNAME}/../.." && pwd)"
export REPO_ROOT
export SCRIPT_UNDER_TEST="${OZO_VI_UNDER_TEST:-${REPO_ROOT}/ozo-virt-install.sh}"

# Write the runner to "${SCRIPT}".
ozo_write_runner() {
    export SCRIPT="${BATS_TEST_TMPDIR}/run-ozo-virt-install"
    cat > "${SCRIPT}" <<'EOF'
#!/bin/bash
# shellcheck source=/dev/null
source "${SCRIPT_UNDER_TEST}"
function ozo-virt-install-is-block-device {
    if [[ -n "${OZO_VI_TEST_BLOCKDEV:-}" ]]; then [[ -b "${1}" ]]; return; fi
    [[ "${1}" == "${BLOCKDEV}" ]]
}
function ozo-virt-install-images-dir {
    printf '%s\n' "${OZO_VI_TEST_IMAGES}"
}
ozo-virt-install-main "$@"
exit $?
EOF
    chmod 0755 "${SCRIPT}"
}

# Set BLOCKDEV: the real node in OZO_VI_TEST_BLOCKDEV if set (it must be a
# block device), otherwise a fake one. Never skips.
ozo_set_blockdev() {
    if [[ -n "${OZO_VI_TEST_BLOCKDEV:-}" ]]
    then
        if [[ ! -b "${OZO_VI_TEST_BLOCKDEV}" ]]
        then
            printf 'OZO_VI_TEST_BLOCKDEV=%s is not a block device\n' "${OZO_VI_TEST_BLOCKDEV}" >&2
            return 1
        fi
        BLOCKDEV="${OZO_VI_TEST_BLOCKDEV}"
    else
        mkdir -p "${BATS_TEST_TMPDIR}/dev"
        BLOCKDEV="${BATS_TEST_TMPDIR}/dev/ozotest-vi-disk"
        : > "${BLOCKDEV}"
    fi
    export BLOCKDEV
}

ozo_write_stubs() {
    local bin="${BATS_TEST_TMPDIR}/bin"
    mkdir -p "${bin}"

    cat > "${bin}/id" <<'EOF'
#!/bin/bash
printf 'id %s\n' "$*" >> "${CALLS}"
if [[ "${1:-}" == "-u" ]]; then printf '%s\n' "${STUB_ID_U:-0}"; exit 0; fi
exec /usr/bin/id "$@"
EOF

    cat > "${bin}/logger" <<'EOF'
#!/bin/bash
printf 'logger %s\n' "$*" >> "${CALLS}"
EOF

    cat > "${bin}/systemctl" <<'EOF'
#!/bin/bash
# STUB_SYSTEMCTL_UNITS: units that exist (for "cat"); STUB_SYSTEMCTL_ENABLED:
# units that are enabled. A successful "start" creates "${STUB_CONNECT_FLAG}"
# (when set), after which the virsh stub can connect.
printf 'systemctl %s\n' "$*" >> "${CALLS}"
unit="${*: -1}"
case "${1:-}" in
    is-active)  exit "${STUB_SYSTEMCTL_ACTIVE:-0}" ;;
    is-enabled) [[ " ${STUB_SYSTEMCTL_ENABLED:-} " == *" ${unit} "* ]]; exit $? ;;
    cat)        [[ " ${STUB_SYSTEMCTL_UNITS:-} " == *" ${unit} "* ]]; exit $? ;;
    start)
        rc="${STUB_SYSTEMCTL_START:-0}"
        if [[ "${rc}" == 0 && -n "${STUB_CONNECT_FLAG:-}" ]]; then touch "${STUB_CONNECT_FLAG}"; fi
        exit "${rc}" ;;
esac
exit 0
EOF

    cat > "${bin}/virsh" <<'EOF'
#!/bin/bash
printf 'virsh %s\n' "$*" >> "${CALLS}"
exists() { grep -qxF -- "$1" "${DOMAINS}" 2>/dev/null; }
case "${1:-}" in
    version|uri)
        if [[ -n "${STUB_CONNECT_FLAG:-}" ]]; then [[ -e "${STUB_CONNECT_FLAG}" ]]; exit $?; fi
        exit "${STUB_VIRSH_CONNECT:-0}" ;;
    list)
        [[ "${STUB_VIRSH_LIST_RC:-0}" == 0 ]] || { echo "error: failed to connect" >&2; exit 1; }
        if [[ " $* " == *" --name "* ]]; then cat "${DOMAINS}" 2>/dev/null; echo; else echo " Id   Name   State"; fi
        exit 0 ;;
    dominfo|domuuid)
        if exists "${2:-}"; then echo "Name: $2"; exit 0; fi
        echo "error: failed to get domain '${2:-}'" >&2; exit 1 ;;
    domblklist)
        name="${*: -1}"
        echo " Type   Device   Target   Source"
        echo "------------------------------------"
        if [[ -n "${STUB_VIRSH_DOMBLK:-}" ]] && exists "${name}"; then
            printf ' block  disk     vda      %s\n' "${STUB_VIRSH_DOMBLK}"
        fi
        exit 0 ;;
    autostart)
        exit "${STUB_VIRSH_AUTOSTART:-0}" ;;
    destroy)
        exit 0 ;;
    undefine)
        exit "${STUB_VIRSH_UNDEFINE_RC:-0}" ;;
esac
exit 0
EOF

    cat > "${bin}/virt-install" <<'EOF'
#!/bin/bash
{
    printf 'virt-install'
    printf ' [%s]' "$@"
    printf '\n'
} >> "${CALLS}"
name=""
while [[ $# -gt 0 ]]; do
    if [[ "$1" == "--name" ]]; then name="${2:-}"; fi
    shift
done
if grep -qxF -- "${name}" "${DOMAINS}" 2>/dev/null; then
    echo "ERROR    Guest name '${name}' is already in use." >&2
    exit 1
fi
if [[ "${STUB_VI_DEFINES:-0}" == 1 ]]; then printf '%s\n' "${name}" >> "${DOMAINS}"; fi
# STUB_VI_CREATES: a disk file virt-install creates before it fails or succeeds
if [[ -n "${STUB_VI_CREATES:-}" ]]; then : > "${STUB_VI_CREATES}"; fi
if [[ "${STUB_VI_RC:-0}" != 0 ]]; then echo "ERROR    stub virt-install failure" >&2; fi
echo "Starting install..."
exit "${STUB_VI_RC:-0}"
EOF

    cat > "${bin}/lsblk" <<'EOF'
#!/bin/bash
printf 'lsblk %s\n' "$*" >> "${CALLS}"
col=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        -o) col="$2"; shift ;;
        -*o) col="$2"; shift ;;
    esac
    shift
done
case "${col}" in
    MOUNTPOINT) printf '%b' "${STUB_LSBLK_MOUNTPOINT:-\n}" ;;
    TYPE)       printf '%b' "${STUB_LSBLK_TYPE:-disk\n}" ;;
    FSTYPE)     printf '%b' "${STUB_LSBLK_FSTYPE:-\n}" ;;
esac
exit "${STUB_LSBLK_RC:-0}"
EOF

    cat > "${bin}/qemu-img" <<'EOF'
#!/bin/bash
# STUB_QEMU_IMG_INFO: what "qemu-img info" prints; STUB_QEMU_IMG_RC: its exit status.
printf 'qemu-img %s\n' "$*" >> "${CALLS}"
printf '%b' "${STUB_QEMU_IMG_INFO:-image: x\nfile format: qcow2\nvirtual size: 24 GiB\n}"
exit "${STUB_QEMU_IMG_RC:-0}"
EOF

    cat > "${bin}/losetup" <<'EOF'
#!/bin/bash
# STUB_LOSETUP_J: what "losetup -j FILE" prints (empty: no loop device).
printf 'losetup %s\n' "$*" >> "${CALLS}"
printf '%b' "${STUB_LOSETUP_J:-}"
EOF

    cat > "${bin}/stat" <<'EOF'
#!/bin/bash
printf 'stat %s\n' "$*" >> "${CALLS}"
[[ "${STUB_STAT_RC:-0}" == 0 ]] || exit "${STUB_STAT_RC}"
printf '%s\n' "${STUB_STAT-0 600}"
EOF

    chmod 0755 "${bin}"/*
    export PATH="${bin}:${PATH}"
}

# Write a valid guest configuration to "${CONF}". Pass NAME=value pairs to
# override or add settings; NAME= (empty) leaves that setting out.
# shellcheck disable=SC2120
ozo_write_config() {
    local -A conf=(
        [OS_LOCATION]="https://repo.almalinux.org/almalinux/10/BaseOS/x86_64/os/"
        [OS_KICKSTART]="https://repositories.onezeroone.dev/ks/ozo-almalinux-10-guest-ks.cfg"
        [KVM_NETWORK]="default"
        [KVM_NETDEV_MODEL]="virtio"
        [VM_HOSTNAME]="guest1"
        [VM_MEMORY]="2048"
        [VM_CPUS]="2"
        [VM_DISK]="${BLOCKDEV}"
        [VM_IP]="10.0.0.10"
        [VM_GATEWAY]="10.0.0.1"
        [VM_NETMASK]="255.255.255.0"
        [VM_NAMESERVER]="1.1.1.1"
        [VM_NETDEV]="enp1s0"
    )
    local pair key
    for pair in "$@"
    do
        key="${pair%%=*}"
        conf[${key}]="${pair#*=}"
    done
    : > "${CONF}"
    for key in "${!conf[@]}"
    do
        if [[ -n "${conf[${key}]}" ]]
        then
            printf '%s="%s"\n' "${key}" "${conf[${key}]}" >> "${CONF}"
        fi
    done
}

ozo_common_setup() {
    export CALLS="${BATS_TEST_TMPDIR}/calls.log"
    export DOMAINS="${BATS_TEST_TMPDIR}/domains"
    export CONF="${BATS_TEST_TMPDIR}/guest.conf"
    # The image directory for qcow2 disk files (the runner's stand-in for /var/lib/libvirt/images), resolved as the script resolves it.
    # The runner reads OZO_VI_TEST_IMAGES, not IMAGES: a "local" in the script with the same name would hide it.
    mkdir -p "${BATS_TEST_TMPDIR}/images"
    IMAGES="$(readlink -f -- "${BATS_TEST_TMPDIR}/images")"
    export IMAGES OZO_VI_TEST_IMAGES="${IMAGES}"
    : > "${CALLS}"
    : > "${DOMAINS}"
    ozo_set_blockdev
    ozo_write_runner
    ozo_write_stubs
    # shellcheck disable=SC2119
    ozo_write_config
}

# Assertions on the recorded calls.
assert_called() {
    grep -qF -- "$1" "${CALLS}" || {
        printf 'expected a call containing: %s\n--- calls ---\n' "$1" >&2
        cat "${CALLS}" >&2
        return 1
    }
}
refute_called() {
    if grep -qF -- "$1" "${CALLS}"
    then
        printf 'unexpected call containing: %s\n--- calls ---\n' "$1" >&2
        cat "${CALLS}" >&2
        return 1
    fi
}
