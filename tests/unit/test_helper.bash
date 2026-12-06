# Shared setup for the ozo-virt-install unit tests.
#
# Every test runs the real script with stub versions of virt-install, virsh,
# systemctl, logger, id, lsblk and stat placed first on PATH, so no KVM host,
# libvirt or root is needed. The stubs record each call in "${CALLS}", one
# line per call, and behave according to the STUB_* variables below.
#
# Domains that "exist" are listed one per line in "${DOMAINS}"; the virsh
# stub reads it and the virt-install stub can add to it.

bats_load_library bats-support
bats_load_library bats-assert

# SCRIPT and REPO_ROOT are used by the .bats files that load this helper.
REPO_ROOT="$(cd "${BATS_TEST_DIRNAME}/../.." && pwd)"
export REPO_ROOT
export SCRIPT="${REPO_ROOT}/ozo-virt-install.sh"

# Find a real block device node; the script checks VM_DISK with [[ -b ]].
ozo_find_block_device() {
    local dev
    for dev in /dev/loop0 /dev/loop1 /dev/vda /dev/sda /dev/nvme0n1 /dev/xvda /dev/sr0 /dev/ram0
    do
        if [[ -b "${dev}" ]]
        then
            printf '%s\n' "${dev}"
            return 0
        fi
    done
    return 1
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
    destroy|undefine)
        exit 0 ;;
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

    cat > "${bin}/stat" <<'EOF'
#!/bin/bash
printf 'stat %s\n' "$*" >> "${CALLS}"
printf '%s\n' "${STUB_STAT:-0 600}"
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
    : > "${CALLS}"
    : > "${DOMAINS}"
    BLOCKDEV="$(ozo_find_block_device)" || skip "no block device node found under /dev"
    export BLOCKDEV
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
