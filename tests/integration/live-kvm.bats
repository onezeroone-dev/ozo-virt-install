#!/usr/bin/env bats
# Live test on a real KVM host: create a guest with ozo-virt-install.sh, then
# check that a second run with the same name, or with a disk another guest
# uses, is refused and leaves the first guest alone. Runs only when asked:
#
#   OZO_VI_INTEGRATION=1 bats tests/integration/live-kvm.bats
#
# Needs root, /dev/kvm, libvirt with the "default" network, virt-install and
# internet access (the guest's installer comes from repo.almalinux.org). The
# guest's disk is a loop device on a sparse file this test creates; nothing
# else on the host is touched. Everything is named ozotest-vi-* and removed
# afterwards.
#
# Optional settings:
#   OZO_VI_CPU           virt-install --cpu value. Default
#                        host-passthrough,disable=tsc-deadline (needed under
#                        nested KVM in Hyper-V; harmless on a physical host).
#   OZO_VI_OSINFO        virt-install --osinfo value. Default almalinux10.
#   OZO_VI_FULL_INSTALL  1 = also wait for the kickstart install to finish
#                        (the guest powers off); slow, up to OZO_VI_TIMEOUT
#                        seconds (default 5400).
#   OZO_VI_KEEP          1 = leave the guest and disk for inspection.

bats_load_library bats-support
bats_load_library bats-assert

NAME="ozotest-vi-guest1"
NAME2="ozotest-vi-guest2"

setup_file() {
    [[ "${OZO_VI_INTEGRATION:-0}" == 1 ]] || skip "set OZO_VI_INTEGRATION=1 to run the live KVM tests"
    # Opted in: a missing prerequisite is a failure, not a skip
    [[ "$(id -u)" == 0 ]] || fail "OZO_VI_INTEGRATION=1 but not root; the live KVM tests need root"
    [[ -e /dev/kvm ]] || fail "OZO_VI_INTEGRATION=1 but there is no /dev/kvm"
    command -v virt-install > /dev/null || fail "OZO_VI_INTEGRATION=1 but virt-install is not installed"

    export REPO_ROOT="$(cd "${BATS_TEST_DIRNAME}/../.." && pwd)"
    export WORK="/var/lib/libvirt/images/ozotest-vi"
    mkdir -p "${WORK}"
    # The kickstart's fixed partitions total about 21.4 GiB; 24 GiB sparse.
    truncate -s 24G "${WORK}/disk.img"
    LOOPDEV="$(losetup --find --show "${WORK}/disk.img")"
    export LOOPDEV
    printf '%s\n' "${LOOPDEV}" > "${WORK}/loopdev"

    write_conf() {
        cat > "$1" <<EOF
OS_LOCATION="https://repo.almalinux.org/almalinux/10/BaseOS/x86_64/os/"
OS_KICKSTART="https://repositories.onezeroone.dev/ks/ozo-almalinux-10-guest-ks.cfg"
KVM_NETWORK="default"
KVM_NETDEV_MODEL="virtio"
VM_HOSTNAME="$2"
VM_MEMORY=2048
VM_CPUS=2
VM_DISK="${LOOPDEV}"
VM_IP="192.168.122.250"
VM_GATEWAY="192.168.122.1"
VM_NETMASK="255.255.255.0"
VM_NAMESERVER="192.168.122.1"
VM_NETDEV="enp1s0"
VM_MAC="52:54:00:0a:7e:51"
VM_CPU="${OZO_VI_CPU:-host-passthrough,disable=tsc-deadline}"
VM_OSINFO="${OZO_VI_OSINFO:-almalinux10}"
EOF
        chmod 0600 "$1"
    }
    write_conf "${WORK}/guest1.conf" "${NAME}"
    write_conf "${WORK}/guest2.conf" "${NAME2}"
}

teardown_file() {
    [[ "${OZO_VI_INTEGRATION:-0}" == 1 && "$(id -u)" == 0 ]] || return 0
    [[ "${OZO_VI_KEEP:-0}" == 1 ]] && return 0
    local work="/var/lib/libvirt/images/ozotest-vi" name
    for name in "${NAME}" "${NAME2}"
    do
        virsh destroy "${name}" > /dev/null 2>&1 || true
        virsh undefine --nvram "${name}" > /dev/null 2>&1 || true
    done
    if [[ -f "${work}/loopdev" ]]
    then
        losetup -d "$(cat "${work}/loopdev")" 2> /dev/null || true
    fi
    rm -rf -- "${work}"
}

@test "live: creates, starts and autostarts a guest" {
    run "${REPO_ROOT}/ozo-virt-install.sh" "${WORK}/guest1.conf"
    echo "${output}"
    assert_success
    assert_output --partial "To interact with your new VM"
    run virsh domstate "${NAME}"
    assert_output "running"
    run virsh dominfo "${NAME}"
    assert_line --regexp '^Autostart: +enable'
    virsh domuuid "${NAME}" > "${WORK}/uuid1"
    if [[ -n "${OZO_VI_CPU:-host-passthrough,disable=tsc-deadline}" ]]
    then
        run virsh dumpxml --inactive "${NAME}"
        assert_output --partial "<cpu mode='host-passthrough'"
    fi
}

@test "live: the serial console shows the installer booting" {
    # Read the guest's serial console (console=ttyS0) through its pty for up
    # to 3 minutes and look for the kernel banner or later boot messages from
    # the installer's initramfs or Anaconda. QEMU may drop output written
    # while nothing has the pty open, so later messages count as well.
    local tty
    tty="$(virsh ttyconsole "${NAME}")"
    [[ -c "${tty}" ]]
    # Raw mode with no echo, so nothing read is sent back to the guest
    stty -F "${tty}" raw -echo
    # grep exits 0 on the first match; timeout exits 124 if none came
    run timeout 180 grep -a -m 1 -E 'dracut|systemd|anaconda|Anaconda|Starting|Reached target|Linux version' < "${tty}"
    echo "status ${status}: ${output}"
    assert_success
    assert_output --regexp '(dracut|systemd|anaconda|Anaconda|Starting|Reached target|Linux version)'
}

@test "live REGRESSION VI-1: a second run with the same name is refused and the guest survives" {
    run "${REPO_ROOT}/ozo-virt-install.sh" "${WORK}/guest1.conf"
    echo "${output}"
    assert_failure 1
    assert_output --partial "already exists"
    run virsh domuuid "${NAME}"
    assert_success
    assert_output "$(cat "${WORK}/uuid1")"
    run virsh domstate "${NAME}"
    assert_output --regexp '^(running|shut off)$'
}

@test "live VI-2: a disk used by another guest is refused, nothing is defined" {
    run "${REPO_ROOT}/ozo-virt-install.sh" "${WORK}/guest2.conf"
    echo "${output}"
    assert_failure 1
    assert_output --partial "is used by guest ${NAME}"
    run virsh dominfo "${NAME2}"
    assert_failure
}

@test "live (optional): the kickstart install finishes and the guest powers off" {
    [[ "${OZO_VI_FULL_INSTALL:-0}" == 1 ]] || skip "set OZO_VI_FULL_INSTALL=1 to wait for the full install"
    local limit="${OZO_VI_TIMEOUT:-5400}" waited=0
    local written
    while [[ "$(virsh domstate "${NAME}")" == running && "${waited}" -lt "${limit}" ]]
    do
        sleep 30
        waited=$((waited + 30))
        # Nothing written to the disk after 15 minutes: the installer is
        # waiting for input (an incomplete kickstart), so stop waiting.
        written="$(virsh domstats --block "${NAME}" | sed -n 's/.*block.0.wr.bytes=//p')"
        if [[ "${waited}" -ge 900 && "${written:-0}" == 0 ]]
        then
            echo "no disk writes after ${waited}s; the installer is probably waiting for input (see: virsh console ${NAME})" >&2
            false
        fi
    done
    echo "waited ${waited}s"
    run virsh domstate "${NAME}"
    assert_output "shut off"
    # The disk now holds the installed system's partitions
    run partx -g -s "${LOOPDEV}"
    echo "${output}"
    assert_success
    # partx -g prints one line per partition; the kickstart makes several
    [[ "$(grep -c . <<< "${output}")" -ge 2 ]]
}
