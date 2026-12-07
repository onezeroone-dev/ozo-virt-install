# Knowledge

Labels: **Verified** (observed or tested, with evidence) · **Inferred**
(reasoned, not tested) · **Hypothesis** (to be tested)

## Environment and commands

- Shared Linux pitfalls (journald tags with spaces, libvirt after install, SSH `restrict` and host keys): `~/Git/Orchestrator/claude/knowledge/linux-pitfalls.md`.

- **Tests** (since 1.1.0, 2026-12-06). **Verified** 2026-12-06 on the OZO Linux Lab (Debian 13 and AlmaLinux 10):
  - Unit (stubs, no KVM, no root, no block device; needs bats with bats-support and bats-assert, and shellcheck): `bats tests/unit/` (64 tests since 2026-12-07, includes shellcheck of both scripts and the example config; none skip). The tests run the script through a runner (`ozo_write_runner` in `tests/unit/test_helper.bash`) that sources it and replaces `ozo-virt-install-is-block-device` so that only a fake path (a regular file under `BATS_TEST_TMPDIR`) counts as a block device; no real device node is used. `OZO_VI_UNDER_TEST=<path>` tests another copy of the script; for copies before 1.1.0 (no replaceable check) add `OZO_VI_TEST_BLOCKDEV=/dev/sda` (a real node; lsblk and virsh are still stubbed). **Verified** 2026-12-06: 62/62 on Alma 10 and Debian 13 as root, and as non-root in a clean `debian:13` container (only bats, helpers and shellcheck; `/dev` has no block nodes); against 1.0.1, 30 fail including the three VI-1 tests; against the pre-fix 1.1.0 script, the three new socket tests fail. The WSL distros have no bats (2026-12-06), so run it on a lab VM: `sh ~/Git/Orchestrator/claude/labs/ozo-lab-sync.sh ~/Git/Orchestrator/ozo-virt-install ozo-lab-debian13` then `ssh ozo-lab-debian13 'cd /root/work/ozo-virt-install && bats tests/unit/'`.
  - Live KVM (only when asked; root, /dev/kvm, internet): `OZO_VI_INTEGRATION=1 bats tests/integration/live-kvm.bats` on `ozo-lab-alma10` (5 tests, 1 opt-in skip; once opted in, not root, no `/dev/kvm` or no virt-install fails setup instead of skipping). The serial-console test reads the guest's pty (`virsh ttyconsole`, `stty raw -echo`) for up to 3 minutes; on 2026-12-06 it caught the kernel banner (`Linux version 6.12.0-264.16.1.el10_3`). Creates `ozotest-vi-guest1` on a loop device over a sparse 24 GiB file in `/var/lib/libvirt/images/ozotest-vi/`, checks the name-clash and shared-disk refusals, and removes everything. `OZO_VI_FULL_INSTALL=1` also waits for the kickstart install to finish; `OZO_VI_KEEP=1` leaves the guest. Don't sync the repo to the VM while it runs (the sync replaces the work directory).
  - Package (only when asked; podman): `OZO_VI_INTEGRATION=1 bash tests/integration/package-test.sh /path/to/1.0.1-tree` builds with `ozo-rpmbuild.sh` (unsigned), rpmlints, installs 1.0.1, upgrades, erases and reinstalls in `almalinux:9` and `almalinux:10` containers. Make the old tree with `git archive <1.0.1 commit> | ssh ozo-lab-alma10 'mkdir -p /root/work/ozo-virt-install-old && tar -x -C /root/work/ozo-virt-install-old'`.
- Run: `sudo /usr/sbin/ozo-virt-install.sh /etc/ozo-virt-install.conf.d/<guest>.conf` on a KVM host with `qemu-kvm`, `libvirt`, `libvirt-client` and `virt-install` installed and the modular libvirt sockets started (see README Prerequisites). Output goes to syslog with tag `OZO Virt-Install`, facility `local0`. The space in the tag means `journalctl -t "OZO Virt-Install"` finds **nothing** (journald stores no `SYSLOG_IDENTIFIER`; the tag is the start of `MESSAGE`). Use `journalctl -g "OZO Virt-Install"` (works with `-p err`) or `journalctl SYSLOG_FACILITY=16`. **Verified** 2026-12-06 with `logger -p local0.err -t ...` on AlmaLinux 10 and Debian 13 (systemd 257), for all four OZO Systems Automation tags.
- **Fresh install leaves libvirt unreachable.** `dnf install libvirt` on EL9 and EL10 enables the modular sockets (preset `90-default.preset`, applied with `systemctl --no-reload preset` in `%posttrans`) but doesn't start them, so `virsh version` fails ("No URI is provided and cannot identify any listening daemon socket") until they're started or the host reboots. The `libvirt` metapackage also doesn't pull `qemu-kvm`, so `virsh version` then fails with "could not find capabilities for arch=x86_64". **Verified** 2026-12-06 in systemd-booted `almalinux:9` (libvirt 11.10.0) and `almalinux:10` (12.5.0) podman containers on `ozo-lab-alma10`: after `systemctl start virtqemud.socket virtnetworkd.socket ...` (the README command) and `dnf install qemu-kvm`, `virsh version` exits 0. Since 2026-12-06 the script itself starts `virtqemud.socket` plus `virtnetworkd.socket` and `virtstoraged.socket` (each if installed) when libvirt doesn't answer on a modular host. **Verified** 2026-12-06 in a systemd-booted `almalinux:10` container (libvirt 12.5.0, virt-install 5.1.0) with every `virt*` unit stopped: with only `virtqemud.socket`, `virt-install --disk path=<file or /dev/loopN>` fails "Failed to connect socket to '/var/run/libvirt/virtstoraged-sock'" (even `--dry-run`); with `virtqemud`+`virtstoraged` only, a real define and start fails "... virtnetworkd-sock"; after the script's `ozo-virt-install-check-libvirt` all three are active and `virt-install --dry-run` succeeds. The README command (all sockets) is still the recommended setup.
- Build: on the build host, `bash ozo-rpmbuild.sh` from the repo root or an extracted release tarball (tars the script, example config, LICENSE, README.md and CHANGELOG.md into `/srv/rpmbuild/SOURCES`, then rpmlint, rpmbuild, sign; exit 1 on any failure). Test builds: `OZO_RPMBUILD_TOPDIR=<dir> OZO_RPMBUILD_NOSIGN=1 bash ozo-rpmbuild.sh`. **Verified** 2026-12-06 in `almalinux:9` and `almalinux:10` containers (unsigned; signing on the real build hosts not run). Since 2026-12-06 the script always passes `--define "_topdir <tree>"` (default `/srv/rpmbuild`, the same as the build hosts' `~/.rpmmacros`), like the other three OZO Systems Automation repos, whose switches now match this one.
- The Windows workstation's WSL distros have no `bats` (WSL AlmaLinux-10 has `shellcheck`). **Verified** 2026-12-06. Use the lab VMs.

## Architecture and key facts

- The script is Bash (`#!/bin/bash`), version 1.1.0, licensed GPL-2.0-only (LICENSE file). It has a `main` guard, so tests can source it. Exit codes 0 and 1. **Verified**.
- Flow (1.1.0): refuse the config (exit 1, not sourced) if it isn't root-owned, is group/other-writable or can't be stat'ed (D4, 2026-12-07; it had warned); source it (with `set +u`); check the 13 required variables, then validate their values (strict patterns, VI-5) and warn on plain-HTTP sources; `VM_DISK` must be a block device; `virsh`, `virt-install`, `systemctl`, `lsblk`, `logger` must exist; libvirt must answer `virsh version` (else start `virtqemud.socket`, plus `virtnetworkd.socket` and `virtstoraged.socket` if installed, on a modular host, `libvirtd` otherwise); refuse an existing guest name or an unreadable guest list; refuse an in-use disk; then `virt-install` (argument array) with `--location`, `inst.ks=`, a static `ip=`, serial console, `--noautoconsole`, plus `--cpu`/`--osinfo` if `VM_CPU`/`VM_OSINFO` are set; then `virsh autostart`. On failure, remove the guest only if this run defined it. **Verified** by unit tests and the live test.
- Optional settings: `VM_MAC`, `VM_CPU` (1.1.0), `VM_OSINFO` (1.1.0). Unset means the 1.0.1 behaviour. **Verified**: tests.
- Only block-device disks are supported (`ozo-virt-install-is-block-device`, a plain `[[ -b ]]`, since 2026-12-06 a function of its own so the unit tests can replace it). **Verified**: script and unit test.
- The RPM (1.1.0) installs `/usr/sbin/ozo-virt-install.sh` (0700), owns `/etc/ozo-virt-install.conf.d` (0750) and ships the example there as `%config(noreplace)`, plus `%license LICENSE` and `%doc README.md CHANGELOG.md`. Requires `bash`, `coreutils`, `/usr/bin/virsh`, `systemd`, `util-linux`, `virt-install`; Recommends `libvirt-daemon-kvm`. **Verified**: package test.
- 1.0.1's example `OS_KICKSTART` (`.../ks/almalinux-10.0-minimal.cfg`) returns **404** (GET, 2026-12-06), so installs from that example could never have completed. `.../ks/ozo-almalinux-10-guest-ks.cfg` returns 200 and is byte-identical to `ozo-kickstart-library`'s file. The 1.1.0 example uses it, over HTTPS. **Verified**.

## Pitfalls and fixes

The items below marked "(1.0.1)" are fixed in 1.1.0; see REVIEW-2026-12-06-CODE.md.

- **virt-install 5.1 on EL10 can't detect AlmaLinux 10 from the BaseOS tree** and stops with "--osinfo/--os-variant OS name is required". **Verified** live 2026-12-06. Set `VM_OSINFO="almalinux10"`. virt-install 4.0+ makes the OS name mandatory, so EL9 hosts may hit it too.
- **Starting `libvirtd` on a modular-daemon host stops `virtqemud`** (`virtqemud.service` has `Conflicts=libvirtd.service`). EL9/EL10 default to the modular daemons. **Verified** on the AlmaLinux 10 lab VM (unit files). 1.0.1 did exactly that whenever `libvirtd` was inactive.
- **Nested KVM in the lab needs `VM_CPU="host-passthrough,disable=tsc-deadline"`** (see `claude/labs/ozo-linux-lab.md`). **Verified** 2026-12-06: the guest booted the installer with it.
- `KVM_NETWORK` is a libvirt network name (`default`), not the bridge (`virbr0`); 1.0.1's example used `virbr0`. **Inferred** from virt-install's `--network network=` semantics; not run live with `virbr0`.
- rpmlint on the built RPM reports deliberate errors for the 0700 script and 0750 directory, and the package test allows exactly these. **Verified**. EL10 rpmlint used to report `incorrect-fsf-address` for the LICENSE with the FSF's old postal address; Lawra replaced it with the FSF's current GPLv2 text, and an EL10 rebuild no longer reports it (**Verified** 2026-12-06, rpmlint 2.8.0 on `ozo-lab-alma10`), so the allow-list entry was removed.

- (1.0.1) **Destroys an existing guest on name clash.** **Verified** 2026-12-06 by the unit test "REGRESSION VI-1" on 1.0.1. If `virt-install` fails for any reason, the else branch runs `virsh destroy ${VM_HOSTNAME}` and `virsh undefine ${VM_HOSTNAME}` (lines 155-157). When the failure is "name already in use", that stops and undefines the existing guest. **Inferred** from the script and `virt-install` behaviour; to be proved by a Bats test with stubs. Fix: check `virsh dominfo` before installing and refuse if the name exists; only clean up a domain this run created.
- Line 67 calls `ozo-err`, which doesn't exist; a missing disk isn't logged (`RETURN=1` is still set). **Verified**: script text.
- Line 109 logs `${1}` inside a function called with no arguments, so the message has an empty file name; it should use `${CONFIGURATION}`. **Verified**.
- Line 176 sends all stdout and stderr of the run to `/dev/null`, so the `virsh list --all` output and the "To interact with your new VM" hint are never shown, and `virt-install` errors aren't captured in the log. **Verified**.
- Expansions are unquoted throughout, and `which` is used instead of `command -v`. **Verified**.
- `SPECS/ozo-virt-install.spec` in `ozo-rpmbuild` lacks the 1.0.1 changelog entry this repo's spec has. **Verified**: diff 2026-12-04.
- README "Usage" shows the command as `ozo-virt-install`, but the installed file is `ozo-virt-install.sh`; the Debian sections say "PENDING". **Verified**.
- The spec's `Requires: bash` omits `virt-install`, `libvirt-client`, `systemd` and `util-linux` (`logger`). **Verified**.

## Developed expertise

- Sourcing a config as root makes the config file code. It's acceptable when only root can write `/etc/ozo-virt-install.conf.d/`, but a parser for `KEY=value` lines would be safer and testable. **Inferred**.

## Hypotheses to test

- (Settled 2026-12-06: the name-clash cleanup bug is real; see Pitfalls.)
- The kickstart's `network --bootproto=dhcp --hostname=almalinux` overrides `VM_IP` and `VM_HOSTNAME` in the installed guest. **Hypothesis**; check on a completed install (`virsh domifaddr`, or the guest's console).

## How `ozo-rpmbuild.sh` is used (the human, 2026-12-06)

- `ozo-rpmbuild.sh` is meant to be run on **each** RPMBuild VM (`OZO AlmaLinux 9
  RPMBuild` and `OZO AlmaLinux 10 RPMBuild`) to produce the RPM for that OS
  version. The packages are all `noarch`, so the OS version barely matters;
  building on each OS establishes the practice of building an RPM on a
  representative OS (the human, 2026-12-06).
- The human thinks they **download and extract the release `.tar.gz` from
  GitHub by hand** on the build host, then run the script from the extracted
  tree. **Unverified**: to check together with the human.
  The script itself only copies files from the current directory; it doesn't
  download anything.
- Consequences for changes to the script: it must work from an extracted
  release tarball, **with no `.git` directory** (so not `git archive`), and on
  both EL9 and EL10 (so `OSRELE`, hard-coded to 10 today, must be **determined at
  runtime**, for example from `rpm -E %{rhel}`; the human, 2026-12-06). Keep the human's steps working; if a change
  would alter them, raise it with the human first.
