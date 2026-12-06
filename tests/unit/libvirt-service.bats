#!/usr/bin/env bats
# Checking that libvirt is reachable. EL9 and EL10 use the modular daemons
# (virtqemud and friends, socket-activated) and leave libvirtd.service
# inactive; starting libvirtd there stops virtqemud (Conflicts=).

load test_helper

setup() {
    ozo_common_setup
}

@test "libvirt reachable (modular daemons, libvirtd inactive): libvirtd is not started" {
    export STUB_VIRSH_CONNECT=0 STUB_SYSTEMCTL_ACTIVE=3
    run "${SCRIPT}" "${CONF}"
    assert_success
    refute_called "systemctl start"
}

@test "libvirt not reachable, monolithic host: libvirtd is started as before" {
    export STUB_CONNECT_FLAG="${BATS_TEST_TMPDIR}/started" STUB_SYSTEMCTL_ACTIVE=3
    export STUB_SYSTEMCTL_UNITS="libvirtd.service" STUB_SYSTEMCTL_ENABLED="libvirtd.service"
    run "${SCRIPT}" "${CONF}"
    assert_success
    assert_called "systemctl start --quiet libvirtd"
    assert_called "virt-install ["
}

@test "libvirt not reachable, modular host: the virtqemud socket is started, not libvirtd" {
    export STUB_CONNECT_FLAG="${BATS_TEST_TMPDIR}/started" STUB_SYSTEMCTL_ACTIVE=3
    export STUB_SYSTEMCTL_UNITS="libvirtd.service virtqemud.socket" STUB_SYSTEMCTL_ENABLED="virtqemud.socket"
    run "${SCRIPT}" "${CONF}"
    assert_success
    assert_called "systemctl start --quiet virtqemud.socket"
    refute_called "systemctl start --quiet libvirtd"
}

@test "libvirt can't be reached or started: exit 1, nothing installed" {
    export STUB_VIRSH_CONNECT=1 STUB_SYSTEMCTL_ACTIVE=3 STUB_SYSTEMCTL_START=1
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    refute_called "virt-install ["
}
