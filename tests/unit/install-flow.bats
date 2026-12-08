#!/usr/bin/env bats
# The install flow: success path, exit codes, output, cleanup after a failed
# install, and the existing-guest regression (VI-1).

load test_helper

setup() {
    ozo_common_setup
}

@test "success: exit 0, virt-install called once, autostart set" {
    run "${SCRIPT}" "${CONF}"
    assert_success
    assert_equal "$(grep -c '^virt-install' "${CALLS}")" 1
    assert_called "virsh autostart guest1"
    assert_called "local0.info"
    assert_called "OZO Virt-Install finished with success."
}

@test "success: the console hint and virsh list are shown, not discarded (VI-6)" {
    run "${SCRIPT}" "${CONF}"
    assert_success
    assert_output --partial 'To interact with your new VM, execute "virsh console guest1"'
    assert_output --partial "Id   Name   State"
}

@test "virt-install gets each value as one argument" {
    run "${SCRIPT}" "${CONF}"
    assert_success
    assert_called "[--name] [guest1] [--memory] [2048] [--vcpus] [2]"
    assert_called "[--disk] [path=${BLOCKDEV}]"
    assert_called "[--network] [network=default,model=virtio]"
    assert_called "[--extra-args] [inst.ks=https://repositories.onezeroone.dev/ks/ozo-almalinux-10-guest-ks.cfg inst.text console=ttyS0,115200n8 ip=10.0.0.10::10.0.0.1:255.255.255.0:guest1:enp1s0:none nameserver=1.1.1.1]"
    assert_called "[--graphics] [none] [--boot] [menu=on]"
}

@test "optional VM_MAC adds mac= to --network" {
    ozo_write_config VM_MAC=52:54:00:01:01:01
    run "${SCRIPT}" "${CONF}"
    assert_success
    assert_called "[--network] [network=default,model=virtio,mac=52:54:00:01:01:01]"
}

@test "without VM_CPU, no --cpu option is passed (unchanged behaviour)" {
    run "${SCRIPT}" "${CONF}"
    assert_success
    refute_called "[--cpu]"
}

@test "optional VM_CPU passes --cpu (for nested KVM labs)" {
    ozo_write_config VM_CPU=host-passthrough,disable=tsc-deadline
    run "${SCRIPT}" "${CONF}"
    assert_success
    assert_called "[--cpu] [host-passthrough,disable=tsc-deadline]"
}

@test "without VM_OSINFO, no --osinfo option is passed (unchanged behaviour)" {
    run "${SCRIPT}" "${CONF}"
    assert_success
    refute_called "[--osinfo]"
}

@test "optional VM_OSINFO passes --osinfo" {
    ozo_write_config VM_OSINFO=almalinux10
    run "${SCRIPT}" "${CONF}"
    assert_success
    assert_called "[--osinfo] [almalinux10]"
}

@test "without VM_BOOT, --boot is menu=on only (unchanged behaviour)" {
    run "${SCRIPT}" "${CONF}"
    assert_success
    assert_called "[--boot] [menu=on]"
    refute_called "uefi"
    refute_called "firmware="
}

@test "VM_BOOT=uefi passes --boot uefi,menu=on" {
    ozo_write_config VM_BOOT=uefi
    run "${SCRIPT}" "${CONF}"
    assert_success
    assert_called "[--boot] [uefi,menu=on]"
}

@test "an invalid VM_BOOT (including bios, which libvirt on EL10 can't select) is named and nothing is installed" {
    local bad
    for bad in efi bios
    do
        : > "${CALLS}"
        ozo_write_config VM_BOOT="${bad}"
        run "${SCRIPT}" "${CONF}"
        assert_failure 1
        assert_called "VM_BOOT '${bad}' must be uefi, or unset for the default firmware (BIOS)."
        refute_called "virt-install ["
    done
}

@test "autostart failure: exit 1" {
    export STUB_VIRSH_AUTOSTART=1
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "Unable to set guest guest1 autostart = TRUE."
}

@test "REGRESSION VI-1: an existing guest of the same name is never destroyed or undefined" {
    printf 'guest1\n' > "${DOMAINS}"
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    refute_called "virsh destroy"
    refute_called "virsh undefine"
}

@test "VI-1: an existing guest name is refused before virt-install runs" {
    printf 'other\nguest1\n' > "${DOMAINS}"
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    refute_called "virt-install ["
    assert_called "A guest named guest1 already exists"
}

@test "VI-1: if the domain list can't be read, refuse rather than guess" {
    export STUB_VIRSH_LIST_RC=1
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    refute_called "virt-install ["
    refute_called "virsh destroy"
}

@test "failed install that defined the guest: this run's guest is cleaned up" {
    export STUB_VI_DEFINES=1 STUB_VI_RC=1
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "virsh destroy guest1"
    grep -qx 'virsh undefine --nvram guest1' "${CALLS}"
}

@test "failed install whose guest can't be undefined: the operator is told how to remove it" {
    export STUB_VI_DEFINES=1 STUB_VI_RC=1 STUB_VIRSH_UNDEFINE_RC=1
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "Unable to undefine the partly created guest guest1; remove it with virsh undefine."
}

@test "failed install that defined nothing: no destroy or undefine" {
    export STUB_VI_RC=1
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    refute_called "virsh destroy"
    refute_called "virsh undefine"
}

@test "virt-install's error is logged, not sent to /dev/null (VI-6)" {
    export STUB_VI_RC=1
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "logger -p local0.err -t ozo-virt-install -- virt-install: ERROR    stub virt-install failure"
    assert_output --partial "stub virt-install failure"
}
