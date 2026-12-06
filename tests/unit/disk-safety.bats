#!/usr/bin/env bats
# VI-2: refuse a VM_DISK that is in use on the host or by another guest.

load test_helper

setup() {
    ozo_common_setup
}

@test "an unused block device is accepted" {
    run "${SCRIPT}" "${CONF}"
    assert_success
}

@test "a mounted device is refused" {
    export STUB_LSBLK_MOUNTPOINT='/srv\n'
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    refute_called "virt-install ["
    assert_called "is mounted or used as swap"
}

@test "a device with a mounted partition is refused" {
    export STUB_LSBLK_MOUNTPOINT='\n\n/boot\n'
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    refute_called "virt-install ["
}

@test "active swap is refused" {
    export STUB_LSBLK_MOUNTPOINT='[SWAP]\n'
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    refute_called "virt-install ["
}

@test "a device with holders (LVM, dm-crypt, RAID on top) is refused" {
    export STUB_LSBLK_TYPE='part\nlvm\nlvm\n'
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    refute_called "virt-install ["
    assert_called "is in use by"
}

@test "plain partitions from an old guest are not a reason to refuse" {
    export STUB_LSBLK_TYPE='disk\npart\npart\n'
    run "${SCRIPT}" "${CONF}"
    assert_success
}

@test "an LVM physical volume is refused" {
    export STUB_LSBLK_FSTYPE='LVM2_member\n'
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    refute_called "virt-install ["
    assert_called "LVM2_member"
}

@test "a RAID member is refused" {
    export STUB_LSBLK_FSTYPE='linux_raid_member\n'
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    refute_called "virt-install ["
}

@test "a disk used by another guest is refused" {
    printf 'prod1\n' > "${DOMAINS}"
    export STUB_VIRSH_DOMBLK="${BLOCKDEV}"
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    refute_called "virt-install ["
    assert_called "is used by guest prod1"
}

@test "lsblk failing is a refusal, not a pass" {
    export STUB_LSBLK_RC=1
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    refute_called "virt-install ["
}
