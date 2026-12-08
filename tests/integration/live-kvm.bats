#!/usr/bin/env bats
# Live test on a real KVM host: create a guest with ozo-virt-install.sh, then
# check that a second run with the same name, or with a disk another guest
# uses, is refused and leaves the first guest alone. Runs only when asked:
#
#   OZO_VI_INTEGRATION=1 bats tests/integration/live-kvm.bats
#
# Needs root, /dev/kvm, libvirt with the "default" network, virt-install and
# internet access (the guest's installer comes from repo.almalinux.org). The
# guest's disk is a loop device on a sparse file this test creates, or a
# qcow2 file (OZO_VI_DISK=qcow2); nothing else on the host is touched.
# Everything is named ozotest-vi-* and removed afterwards.
#
# Optional settings:
#   OZO_VI_CPU           virt-install --cpu value. Default
#                        host-passthrough,disable=tsc-deadline (needed under
#                        nested KVM in Hyper-V; harmless on a physical host).
#   OZO_VI_OSINFO        virt-install --osinfo value. Default almalinux10.
#   OZO_VI_BOOT          VM_BOOT for the guest: uefi, or unset (default) for
#                        virt-install's choice (BIOS with virt-install 5.1).
#   OZO_VI_DISK          loop (default): a loop device over a sparse file;
#                        qcow2: a qcow2 file the script creates
#                        (VM_DISK_SIZE=24).
#   OZO_VI_KICKSTART     the kickstart URL. Default the published
#                        ozo-almalinux-10-guest-ks.cfg; point it at a copy
#                        served from the host to test an unpublished one.
#   OZO_VI_FULL_INSTALL  1 = also wait for the kickstart install to finish
#                        (the guest powers off), then start the installed
#                        guest and wait for its guest agent; slow, up to
#                        OZO_VI_TIMEOUT seconds (default 5400) for the
#                        install.
#   OZO_VI_KEEP          1 = leave the guest and disk for inspection.

bats_load_library bats-support
bats_load_library bats-assert

NAME="ozotest-vi-guest1"
NAME2="ozotest-vi-guest2"
MAC="52:54:00:0a:7e:51"

setup_file() {
    [[ "${OZO_VI_INTEGRATION:-0}" == 1 ]] || skip "set OZO_VI_INTEGRATION=1 to run the live KVM tests"
    # Opted in: a missing prerequisite is a failure, not a skip
    [[ "$(id -u)" == 0 ]] || fail "OZO_VI_INTEGRATION=1 but not root; the live KVM tests need root"
    [[ -e /dev/kvm ]] || fail "OZO_VI_INTEGRATION=1 but there is no /dev/kvm"
    command -v virt-install > /dev/null || fail "OZO_VI_INTEGRATION=1 but virt-install is not installed"
    [[ "${OZO_VI_DISK:-loop}" =~ ^(loop|qcow2)$ ]] || fail "OZO_VI_DISK must be loop or qcow2"

    export REPO_ROOT="$(cd "${BATS_TEST_DIRNAME}/../.." && pwd)"
    export WORK="/var/lib/libvirt/images/ozotest-vi"
    mkdir -p "${WORK}"
    # The kickstart's fixed partitions total about 21.4 GiB; 24 GiB sparse.
    if [[ "${OZO_VI_DISK:-loop}" == qcow2 ]]
    then
        export DISK="${WORK}/${NAME}.qcow2" DISK_SIZE="24"
    else
        truncate -s 24G "${WORK}/disk.img"
        DISK="$(losetup --find --show "${WORK}/disk.img")"
        export DISK DISK_SIZE=""
        printf '%s\n' "${DISK}" > "${WORK}/loopdev"
    fi

    write_conf() {
        cat > "$1" <<EOC
OS_LOCATION="https://repo.almalinux.org/almalinux/10/BaseOS/x86_64/os/"
OS_KICKSTART="${OZO_VI_KICKSTART:-https://repositories.onezeroone.dev/ks/ozo-almalinux-10-guest-ks.cfg}"
KVM_NETWORK="default"
KVM_NETDEV_MODEL="virtio"
VM_HOSTNAME="$2"
VM_MEMORY=2048
VM_CPUS=2
VM_DISK="${DISK}"
VM_IP="192.168.122.250"
VM_GATEWAY="192.168.122.1"
VM_NETMASK="255.255.255.0"
VM_NAMESERVER="192.168.122.1"
VM_NETDEV="enp1s0"
VM_MAC="${MAC}"
VM_CPU="${OZO_VI_CPU:-host-passthrough,disable=tsc-deadline}"
VM_OSINFO="${OZO_VI_OSINFO:-almalinux10}"
EOC
        if [[ -n "${OZO_VI_BOOT:-}" ]]
        then
            printf 'VM_BOOT="%s"\n' "${OZO_VI_BOOT}" >> "$1"
        fi
        # Only the first guest creates the qcow2 file; the second names it as it is
        if [[ -n "${DISK_SIZE}" && "$2" == "${NAME}" ]]
        then
            printf 'VM_DISK_SIZE="%s"\n' "${DISK_SIZE}" >> "$1"
        fi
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
    run virsh dumpxml --inactive "${NAME}"
    if [[ -n "${OZO_VI_CPU:-host-passthrough,disable=tsc-deadline}" ]]
    then
        assert_output --partial "<cpu mode='host-passthrough'"
    fi
    # The firmware asked for: UEFI has a loader; BIOS (and the default) has none
    if [[ "${OZO_VI_BOOT:-}" == uefi ]]
    then
        assert_output --regexp "<os firmware='efi'>|<loader "
    else
        refute_output --partial "<loader "
    fi
    # The guest's disk is the one configured
    assert_output --partial "${DISK}"
}

@test "live: a qcow2 disk file is created as qcow2 with an SELinux image label (qcow2 mode only)" {
    [[ "${OZO_VI_DISK:-loop}" == qcow2 ]] || skip "OZO_VI_DISK is not qcow2"
    run qemu-img info -U "${DISK}"
    echo "${output}"
    assert_success
    assert_line "file format: qcow2"
    assert_line --regexp '^virtual size: 24 GiB'
    if command -v getenforce > /dev/null && [[ "$(getenforce)" != Disabled ]]
    then
        run ls -Z "${DISK}"
        echo "${output}"
        assert_output --regexp 'virt_image_t|svirt_image_t'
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
    if [[ "${OZO_VI_DISK:-loop}" == qcow2 ]]
    then
        # The running guest's QEMU has the file open
        assert_output --partial "is open in another process"
    fi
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
    if [[ "${OZO_VI_DISK:-loop}" == qcow2 ]]
    then
        # The installed system takes more than 1 GiB of the qcow2 file
        run qemu-img info -U "${DISK}"
        echo "${output}"
        [[ "$(du -B1 "${DISK}" | cut -f1)" -gt 1073741824 ]]
    else
        # The disk now holds the installed system's partitions; show them (biosboot or EFI system partition first)
        run partx -g -s -o NR,START,SECTORS,SIZE,TYPE "${DISK}"
        echo "${output}"
        assert_success
        # partx -g prints one line per partition; the kickstart makes several
        [[ "$(grep -c . <<< "${output}")" -ge 2 ]]
    fi
}

@test "live (optional): the installed guest boots from its disk and its guest agent answers" {
    [[ "${OZO_VI_FULL_INSTALL:-0}" == 1 ]] || skip "set OZO_VI_FULL_INSTALL=1 to wait for the full install"
    [[ "$(virsh domstate "${NAME}")" == "shut off" ]] || fail "the install didn't finish (previous test)"
    local waited=0
    # virt-install adds the guest agent channel, and the kickstart installs qemu-guest-agent
    run virsh dumpxml --inactive "${NAME}"
    assert_output --partial "org.qemu.guest_agent.0"
    run virsh start "${NAME}"
    assert_success
    # Wait up to 10 minutes for the installed system's guest agent (a stale DHCP lease from an earlier run can't pass this)
    until virsh qemu-agent-command "${NAME}" '{"execute":"guest-ping"}' > /dev/null 2>&1 || [[ "${waited}" -ge 600 ]]
    do
        sleep 15
        waited=$((waited + 15))
    done
    echo "waited ${waited}s"
    run virsh qemu-agent-command "${NAME}" '{"execute":"guest-ping"}'
    assert_success
    # Show the installed system's addresses and host name (the kickstart's DHCP and host name, not VM_IP and VM_HOSTNAME)
    virsh domifaddr --source agent "${NAME}" || true
    virsh qemu-agent-command "${NAME}" '{"execute":"guest-get-host-name"}' || true
}
