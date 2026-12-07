#!/usr/bin/env bats
# qcow2 disk files (2.0.0): VM_DISK naming a .qcow2 file in the image
# directory, VM_DISK_SIZE to create it, and the refusals for a file that is
# in use or unsafe. The image directory is "${IMAGES}", a temporary
# directory (the runner replaces ozo-virt-install-images-dir); qemu-img and
# losetup are stubs.

load test_helper

setup() {
    ozo_common_setup
    QCOW="${IMAGES}/guest1.qcow2"
}

teardown() {
    # Stop a process a test left holding a disk file open
    if [[ -n "${HOLDER:-}" ]]
    then
        kill "${HOLDER}" 2> /dev/null || true
    fi
}

@test "a missing qcow2 file is created with VM_DISK_SIZE GiB" {
    ozo_write_config VM_DISK="${QCOW}" VM_DISK_SIZE=24
    run "${SCRIPT}" "${CONF}"
    assert_success
    assert_called "[--disk] [path=${QCOW},size=24,format=qcow2]"
    # Nothing to inspect yet: no qemu-img, and the block-device checks don't run
    refute_called "qemu-img"
    refute_called "lsblk"
}

@test "a missing qcow2 file without VM_DISK_SIZE is refused" {
    ozo_write_config VM_DISK="${QCOW}"
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "VM disk file ${QCOW} does not exist; set VM_DISK_SIZE (in GiB) to create it."
    refute_called "virt-install ["
}

@test "an existing, unused qcow2 file is used as it is" {
    : > "${QCOW}"
    ozo_write_config VM_DISK="${QCOW}"
    run "${SCRIPT}" "${CONF}"
    assert_success
    assert_called "[--disk] [path=${QCOW},format=qcow2]"
    refute_called "size="
    assert_called "qemu-img info -- ${QCOW}"
    assert_called "losetup -j ${QCOW}"
}

@test "an existing qcow2 file with VM_DISK_SIZE: warned that the size is ignored, file used as it is" {
    : > "${QCOW}"
    ozo_write_config VM_DISK="${QCOW}" VM_DISK_SIZE=24
    run "${SCRIPT}" "${CONF}"
    assert_success
    assert_called "logger -p local0.warning -t ozo-virt-install -- VM disk file ${QCOW} exists, so it is used as it is and VM_DISK_SIZE is ignored."
    assert_called "[--disk] [path=${QCOW},format=qcow2]"
}

@test "a qcow2 file in a directory below the image directory is accepted" {
    mkdir -p "${IMAGES}/sub"
    ozo_write_config VM_DISK="${IMAGES}/sub/guest1.qcow2" VM_DISK_SIZE=8
    run "${SCRIPT}" "${CONF}"
    assert_success
    assert_called "[--disk] [path=${IMAGES}/sub/guest1.qcow2,size=8,format=qcow2]"
}

@test "an image directory reached through a symbolic link still works" {
    ln -s "${IMAGES}" "${BATS_TEST_TMPDIR}/images-link"
    export OZO_VI_TEST_IMAGES="${BATS_TEST_TMPDIR}/images-link"
    ozo_write_config VM_DISK="${BATS_TEST_TMPDIR}/images-link/guest1.qcow2" VM_DISK_SIZE=8
    run "${SCRIPT}" "${CONF}"
    assert_success
    assert_called "[--disk] [path=${QCOW},size=8,format=qcow2]"
}

@test "an image directory that can't be determined refuses every file (never all of /)" {
    local dir
    for dir in "" "/"
    do
        : > "${CALLS}"
        export OZO_VI_TEST_IMAGES="${dir}"
        ozo_write_config VM_DISK="${QCOW}" VM_DISK_SIZE=8
        run "${SCRIPT}" "${CONF}"
        assert_failure 1
        assert_called "Unable to determine the image directory"
        refute_called "virt-install ["
    done
}

@test "a qcow2 file outside the image directory is refused" {
    ozo_write_config VM_DISK="${BATS_TEST_TMPDIR}/guest1.qcow2" VM_DISK_SIZE=8
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "must be in ${IMAGES} or a directory below it"
    refute_called "virt-install ["
}

@test "a path that climbs out of the image directory with .. is refused" {
    ozo_write_config VM_DISK="${IMAGES}/../guest1.qcow2" VM_DISK_SIZE=8
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "must be in ${IMAGES} or a directory below it"
    refute_called "virt-install ["
}

@test "a symbolic link in the image directory pointing outside it is refused" {
    : > "${BATS_TEST_TMPDIR}/elsewhere.qcow2"
    ln -s "${BATS_TEST_TMPDIR}/elsewhere.qcow2" "${QCOW}"
    ozo_write_config VM_DISK="${QCOW}"
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "must be in ${IMAGES} or a directory below it"
    refute_called "virt-install ["
}

@test "a relative path or one with unusual characters is refused" {
    local bad
    for bad in "guest1.qcow2" "${IMAGES}/guest*.qcow2" "${IMAGES}/guest[1].qcow2"
    do
        : > "${CALLS}"
        ozo_write_config VM_DISK="${bad}" VM_DISK_SIZE=8
        run "${SCRIPT}" "${CONF}"
        assert_failure 1
        assert_called "must be an absolute path of letters, digits"
        refute_called "virt-install ["
    done
}

@test "a qcow2 file whose directory doesn't exist is refused" {
    ozo_write_config VM_DISK="${IMAGES}/nodir/guest1.qcow2" VM_DISK_SIZE=8
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "Directory ${IMAGES}/nodir for VM disk file"
    refute_called "virt-install ["
}

@test "a directory named .qcow2 is refused" {
    mkdir "${QCOW}"
    ozo_write_config VM_DISK="${QCOW}"
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "exists but is not a regular file"
    refute_called "virt-install ["
}

@test "a qcow2 file used by another guest is refused" {
    : > "${QCOW}"
    printf 'prod1\n' > "${DOMAINS}"
    export STUB_VIRSH_DOMBLK="${QCOW}"
    ozo_write_config VM_DISK="${QCOW}"
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "VM disk file ${QCOW} is used by guest prod1."
    refute_called "virt-install ["
}

@test "a missing qcow2 file that another guest's definition names is refused" {
    printf 'prod1\n' > "${DOMAINS}"
    export STUB_VIRSH_DOMBLK="${QCOW}"
    ozo_write_config VM_DISK="${QCOW}" VM_DISK_SIZE=8
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "VM disk file ${QCOW} is used by guest prod1."
    refute_called "virt-install ["
}

@test "a qcow2 file open in another process is refused" {
    : > "${QCOW}"
    # A process of our own holds the file open, as a running QEMU would
    sleep 60 3< "${QCOW}" > /dev/null 2>&1 &
    HOLDER=$!
    ozo_write_config VM_DISK="${QCOW}"
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "VM disk file ${QCOW} is open in another process"
    refute_called "virt-install ["
}

@test "a qcow2 file attached to a loop device is refused" {
    : > "${QCOW}"
    export STUB_LOSETUP_J="/dev/loop7: []: (${QCOW})\n"
    ozo_write_config VM_DISK="${QCOW}"
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "is attached to a loop device"
    refute_called "virt-install ["
}

@test "a file qemu-img can't read (for example locked by a running guest) is refused" {
    : > "${QCOW}"
    export STUB_QEMU_IMG_INFO='qemu-img: Could not open: Failed to get shared "write" lock\n' STUB_QEMU_IMG_RC=1
    ozo_write_config VM_DISK="${QCOW}"
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "Unable to inspect VM disk file ${QCOW} with qemu-img"
    refute_called "virt-install ["
}

@test "a .qcow2 file that is really raw is refused" {
    : > "${QCOW}"
    export STUB_QEMU_IMG_INFO='image: x\nfile format: raw\n'
    ozo_write_config VM_DISK="${QCOW}"
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "is not a qcow2 image"
    refute_called "virt-install ["
}

@test "a qcow2 file with a backing file or an external data file is refused" {
    local info
    : > "${QCOW}"
    ozo_write_config VM_DISK="${QCOW}"
    for info in 'file format: qcow2\nbacking file: /etc/shadow\n' \
        'file format: qcow2\nFormat specific information:\n    data file: /dev/sda\n'
    do
        : > "${CALLS}"
        export STUB_QEMU_IMG_INFO="${info}"
        run "${SCRIPT}" "${CONF}"
        assert_failure 1
        assert_called "has a backing file or an external data file"
        refute_called "virt-install ["
    done
}

@test "a qcow2 disk needs qemu-img; a block device still doesn't" {
    local SAVEDPATH="${PATH}" tool
    rm "${BATS_TEST_TMPDIR}/bin/qemu-img"
    # Hide a real qemu-img: run with a PATH of the stubs and links to the basic tools the script and stubs use
    mkdir -p "${BATS_TEST_TMPDIR}/basics"
    for tool in bash cat find grep mktemp readlink rm sed awk touch
    do
        if command -v "${tool}" > /dev/null && [[ "$(command -v "${tool}")" == /* ]]
        then
            ln -sf "$(command -v "${tool}")" "${BATS_TEST_TMPDIR}/basics/${tool}"
        fi
    done
    export PATH="${BATS_TEST_TMPDIR}/bin:${BATS_TEST_TMPDIR}/basics"
    ozo_write_config VM_DISK="${QCOW}" VM_DISK_SIZE=8
    run "${BATS_TEST_TMPDIR}/basics/bash" "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "Missing qemu-img binary."
    : > "${CALLS}"
    ozo_write_config
    run "${BATS_TEST_TMPDIR}/basics/bash" "${SCRIPT}" "${CONF}"
    export PATH="${SAVEDPATH}"
    assert_success
    refute_called "Missing qemu-img binary."
}

@test "VM_DISK_SIZE with a block device is refused" {
    ozo_write_config VM_DISK_SIZE=24
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "VM_DISK_SIZE applies only to qcow2 disk files"
    refute_called "virt-install ["
}

@test "a block device keeps its exact disk option and checks (unchanged behaviour)" {
    run "${SCRIPT}" "${CONF}"
    assert_success
    assert_called "[--disk] [path=${BLOCKDEV}] [--network]"
    assert_called "lsblk -nr -o MOUNTPOINT"
    refute_called "qemu-img"
    refute_called "losetup"
}

@test "a non-qcow2 path that isn't a block device gets the old message" {
    ozo_write_config VM_DISK="${IMAGES}/guest1.img"
    : > "${IMAGES}/guest1.img"
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "VM disk device ${IMAGES}/guest1.img does not exist."
    refute_called "virt-install ["
}

@test "failed install: a disk file this run created is removed" {
    export STUB_VI_DEFINES=1 STUB_VI_RC=1 STUB_VI_CREATES="${QCOW}"
    ozo_write_config VM_DISK="${QCOW}" VM_DISK_SIZE=8
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "Removing the disk file ${QCOW} this run created."
    [[ ! -e "${QCOW}" ]]
}

@test "failed install: an existing disk file is never removed" {
    printf 'keep\n' > "${QCOW}"
    export STUB_VI_DEFINES=1 STUB_VI_RC=1
    ozo_write_config VM_DISK="${QCOW}"
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    refute_called "Removing the disk file"
    grep -qx keep "${QCOW}"
}

@test "failed install: a created disk file that another guest's definition now names is kept" {
    # Another guest (prod1) starts naming the file while virt-install runs, so the check before it passes and the one after it doesn't
    local bin="${BATS_TEST_TMPDIR}/bin"
    mv "${bin}/virt-install" "${bin}/virt-install.real"
    mv "${bin}/virsh" "${bin}/virsh.real"
    cat > "${bin}/virt-install" <<'STUB'
#!/bin/bash
"${0}.real" "$@"
rc=$?
printf 'prod1\n' >> "${DOMAINS}"
exit "${rc}"
STUB
    # Undefining guest1 removes it, so only prod1 can name the file afterwards
    cat > "${bin}/virsh" <<'STUB'
#!/bin/bash
if [[ "${1:-}" == "undefine" ]]; then
    grep -vxF -- "${*: -1}" "${DOMAINS}" > "${DOMAINS}.new"
    mv "${DOMAINS}.new" "${DOMAINS}"
fi
exec "${0}.real" "$@"
STUB
    chmod 0755 "${bin}/virt-install" "${bin}/virsh"
    export STUB_VI_DEFINES=1 STUB_VI_RC=1 STUB_VI_CREATES="${QCOW}" STUB_VIRSH_DOMBLK="${QCOW}"
    ozo_write_config VM_DISK="${QCOW}" VM_DISK_SIZE=8
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "virsh undefine --nvram guest1"
    assert_called "VM disk file ${QCOW} is used by guest prod1."
    refute_called "used by guest guest1"
    refute_called "Removing the disk file"
    [[ -f "${QCOW}" ]]
}
