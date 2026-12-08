#!/usr/bin/env bats
# Configuration checks: arguments, the configuration file, required settings,
# value validation (VI-5), plain-HTTP warnings (VI-3) and file ownership (VI-4).

load test_helper

setup() {
    ozo_common_setup
}

@test "no argument: exit 1 and a usage message" {
    run "${SCRIPT}"
    assert_failure 1
    assert_called "Please specify a configuration file"
    refute_called "virt-install ["
}

@test "missing configuration file: the message names the file" {
    run "${SCRIPT}" "${BATS_TEST_TMPDIR}/nope.conf"
    assert_failure 1
    assert_called "Cannot find/read configuration file ${BATS_TEST_TMPDIR}/nope.conf."
}

@test "not root: exit 1, nothing installed" {
    export STUB_ID_U=1000
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "Please run this script as root."
    refute_called "virt-install ["
}

@test "each required setting, when missing, is named and stops the run" {
    local var
    for var in OS_LOCATION OS_KICKSTART KVM_NETWORK KVM_NETDEV_MODEL VM_HOSTNAME VM_MEMORY VM_CPUS VM_DISK VM_IP VM_GATEWAY VM_NETMASK VM_NAMESERVER VM_NETDEV
    do
        : > "${CALLS}"
        ozo_write_config "${var}="
        run "${SCRIPT}" "${CONF}"
        assert_failure 1
        assert_called "User-defined variable ${var} is not set."
        refute_called "virt-install ["
    done
}

@test "a VM_DISK that isn't a block device is logged and refused" {
    ozo_write_config VM_DISK="${BATS_TEST_TMPDIR}/not-a-device"
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "VM disk device ${BATS_TEST_TMPDIR}/not-a-device does not exist."
    refute_called "virt-install ["
}

@test "missing binary is reported" {
    rm "${BATS_TEST_TMPDIR}/bin/virt-install"
    # Hide any real virt-install on this machine.
    local SAVEDPATH="${PATH}"
    export PATH="${BATS_TEST_TMPDIR}/bin:/nonexistent"
    run /bin/bash "${SCRIPT}" "${CONF}"
    export PATH="${SAVEDPATH}"
    assert_failure 1
    assert_called "Missing virt-install binary."
}

@test "VI-5: values that would inject installer arguments are refused" {
    local bad
    for bad in 'VM_HOSTNAME=guest1 inst.sshd' 'VM_HOSTNAME=guest:1' 'VM_IP=10.0.0.10 inst.vnc' \
        'VM_IP=10.0.0.300' 'VM_GATEWAY=gw' 'VM_NETMASK=255.255.255.0 x' 'VM_NETMASK=33' \
        'VM_NAMESERVER=1.1.1.1 inst.sshd' 'VM_NETDEV=en p1s0' 'VM_NETDEV=enp1s0:x' \
        'OS_KICKSTART=https://example.com/ks.cfg inst.sshd' 'VM_MAC=52:54:00:01:01:01,model=e1000' \
        'VM_MAC=zz:54:00:01:01:01' 'VM_MEMORY=lots' 'VM_MEMORY=0' 'VM_CPUS=2 --boot' \
        'KVM_NETWORK=default,mac=52:54:00:00:00:01' 'KVM_NETDEV_MODEL=virtio x' \
        "VM_DISK=${BLOCKDEV},cache=none" 'VM_CPU=host passthrough' 'VM_OSINFO=alma linux10' \
        'VM_BOOT=efi' 'VM_BOOT=uefi,menu=off' 'VM_BOOT=UEFI'
    do
        : > "${CALLS}"
        ozo_write_config "${bad}"
        run "${SCRIPT}" "${CONF}"
        assert_failure 1
        refute_called "virt-install ["
        assert_called "${bad%%=*}"
    done
}

@test "VI-5: a VM_DISK_SIZE that isn't a whole number of GiB is refused" {
    # A qcow2 disk file, so the size check itself is reached (a block device is refused earlier, for having any size at all)
    local bad
    for bad in '0' '20G' '20,sparse=no' '020'
    do
        : > "${CALLS}"
        ozo_write_config VM_DISK="${IMAGES}/guest1.qcow2" VM_DISK_SIZE="${bad}"
        run "${SCRIPT}" "${CONF}"
        assert_failure 1
        refute_called "virt-install ["
        assert_called "VM_DISK_SIZE '${bad}' must be a whole number of GiB."
    done
}

@test "VI-5: valid variants still pass" {
    local good
    for good in 'VM_NETMASK=24' 'VM_NAMESERVER=2606:4700:4700::1111' 'VM_HOSTNAME=web01.example.com' \
        'VM_HOSTNAME=a' 'VM_MEMORY=4096' 'VM_CPUS=4' 'VM_MAC=52:54:00:AB:cd:01' 'KVM_NETWORK=br0' \
        'VM_BOOT=uefi'
    do
        : > "${CALLS}"
        ozo_write_config "${good}"
        run "${SCRIPT}" "${CONF}"
        assert_success
    done
}

@test "VI-3: plain-HTTP install source and kickstart are warned about, not refused" {
    ozo_write_config OS_LOCATION=http://repo.almalinux.org/almalinux/10/BaseOS/x86_64/os/ \
        OS_KICKSTART=http://example.com/ks.cfg
    run "${SCRIPT}" "${CONF}"
    assert_success
    assert_called "local0.warning"
    assert_called "OS_LOCATION uses plain HTTP"
    assert_called "OS_KICKSTART uses plain HTTP"
}

@test "VI-3: HTTPS sources give no warning" {
    run "${SCRIPT}" "${CONF}"
    assert_success
    refute_called "plain HTTP"
}

@test "VI-4: a configuration not owned by root is refused and not run" {
    export STUB_STAT="1000 644"
    printf 'touch "%s"\n' "${BATS_TEST_TMPDIR}/sourced" >> "${CONF}"
    run "${SCRIPT}" "${CONF}"
    assert_failure
    assert_called "logger -p local0.err -t ozo-virt-install -- Configuration file ${CONF} is not owned by root"
    refute_called "virt-install ["
    [[ ! -e "${BATS_TEST_TMPDIR}/sourced" ]]
}

@test "VI-4: a configuration writable by group or others is refused and not run (0666, 0664, 0646)" {
    local mode
    printf 'touch "%s"\n' "${BATS_TEST_TMPDIR}/sourced" >> "${CONF}"
    for mode in 666 664 646
    do
        export STUB_STAT="0 ${mode}"
        : > "${CALLS}"
        run "${SCRIPT}" "${CONF}"
        assert_failure
        assert_called "logger -p local0.err -t ozo-virt-install -- Configuration file ${CONF} is writable by group or others"
        [[ ! -e "${BATS_TEST_TMPDIR}/sourced" ]]
    done
}

@test "VI-4: a configuration whose owner and mode can't be read is refused and not run" {
    export STUB_STAT=""
    export STUB_STAT_RC=1
    printf 'touch "%s"\n' "${BATS_TEST_TMPDIR}/sourced" >> "${CONF}"
    run "${SCRIPT}" "${CONF}"
    assert_failure
    assert_called "logger -p local0.err -t ozo-virt-install -- Could not read the owner and mode of ${CONF}"
    refute_called "is not owned by root"
    [[ ! -e "${BATS_TEST_TMPDIR}/sourced" ]]
}

@test "VI-4: a root-owned 0644 configuration is accepted" {
    export STUB_STAT="0 644"
    run "${SCRIPT}" "${CONF}"
    assert_success
    refute_called "not owned by root"
    refute_called "writable by group or others"
}

@test "the real block-device check refuses a regular file, a character device and a missing path" {
    # A dedicated regular file, not ${BLOCKDEV}: that is a real device when OZO_VI_TEST_BLOCKDEV is set
    local path regular="${BATS_TEST_TMPDIR}/regular-file"
    # The function must exist, or every call below would fail with "command not found" and pass hollowly
    run bash -c 'source "$1" && declare -F ozo-virt-install-is-block-device' _ "${SCRIPT_UNDER_TEST}"
    assert_success
    : > "${regular}"
    for path in "${regular}" /dev/null "${BATS_TEST_TMPDIR}/missing"
    do
        run bash -c 'source "$1" && ozo-virt-install-is-block-device "$2"' _ "${SCRIPT_UNDER_TEST}" "${path}"
        assert_failure
    done
}

@test "the real block-device check is a plain -b test (the unit tests replace it)" {
    run bash -c 'source "$1" && declare -f ozo-virt-install-is-block-device' _ "${SCRIPT_UNDER_TEST}"
    assert_success
    assert_output --partial '[[ -b "${1}" ]]'
}
