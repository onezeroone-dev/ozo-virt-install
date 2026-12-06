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

@test "libvirt not reachable, modular host: the network and storage sockets are started too" {
    export STUB_CONNECT_FLAG="${BATS_TEST_TMPDIR}/started" STUB_SYSTEMCTL_ACTIVE=3
    export STUB_SYSTEMCTL_UNITS="libvirtd.service virtqemud.socket virtnetworkd.socket virtstoraged.socket"
    export STUB_SYSTEMCTL_ENABLED="virtqemud.socket virtnetworkd.socket virtstoraged.socket"
    run "${SCRIPT}" "${CONF}"
    assert_success
    assert_called "systemctl start --quiet virtqemud.socket virtnetworkd.socket virtstoraged.socket"
    refute_called "systemctl start --quiet libvirtd"
    assert_called "virt-install ["
}

@test "libvirt not reachable, modular host without virtstoraged: only installed sockets are started" {
    export STUB_CONNECT_FLAG="${BATS_TEST_TMPDIR}/started" STUB_SYSTEMCTL_ACTIVE=3
    export STUB_SYSTEMCTL_UNITS="virtqemud.socket virtnetworkd.socket"
    run "${SCRIPT}" "${CONF}"
    assert_success
    grep -qx 'systemctl start --quiet virtqemud.socket virtnetworkd.socket' "${CALLS}"
}

@test "libvirt not reachable, modular host, sockets fail to start: exit 1, libvirtd never started" {
    export STUB_VIRSH_CONNECT=1 STUB_SYSTEMCTL_ACTIVE=3 STUB_SYSTEMCTL_START=1
    export STUB_SYSTEMCTL_UNITS="virtqemud.socket virtnetworkd.socket"
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "Unable to start virtqemud.socket virtnetworkd.socket."
    refute_called "systemctl start --quiet libvirtd"
    refute_called "virt-install ["
}

@test "sockets start but libvirt still does not answer: exit 1, nothing installed" {
    export STUB_VIRSH_CONNECT=1 STUB_SYSTEMCTL_ACTIVE=3
    export STUB_SYSTEMCTL_UNITS="virtqemud.socket"
    run "${SCRIPT}" "${CONF}"
    assert_failure 1
    assert_called "Started virtqemud.socket, but libvirt still does not answer."
    refute_called "virt-install ["
}
