# Code review: ozo-virt-install (2026-12-06)

Reviewer: Linny. Branch `development`, reviewed at version 1.0.1 (commit
`0a9aa9c`), fixed in the same cycle to 1.1.0 (decision D2). "Old" line
numbers are in the 1.0.1 files; "new" ones in the 1.1.0 files.

## Method

- `shellcheck` 0.10.0 on both scripts (OZO Linux Lab, Debian 13 and
  AlmaLinux 10): 1.0.1 exit 1 (`ozo-virt-install.sh`: SC2120, SC1090,
  SC2043, SC2086 x11; `ozo-rpmbuild.sh`: SC2148 no shebang, SC2164 x2,
  SC2103). 1.1.0: clean, and now a test.
- `rpmlint` 2.x on the spec: clean before and after. On the built RPM, in
  `almalinux:9` and `almalinux:10` containers on the AlmaLinux lab VM
  (`tests/integration/package-test.sh`): see "rpmlint on the RPM" below.
- Bats unit suite with stubbed `virt-install`, `virsh`, `systemctl`,
  `logger`, `id`, `lsblk`, `stat` (`tests/unit/`), run against 1.0.1 and
  1.1.0; live tests on nested KVM on the AlmaLinux lab VM
  (`tests/integration/live-kvm.bats`).
- `curl` GET of the example's URLs (read-only).

## Must fix

1. **Failure cleanup destroys an existing guest of the same name.**
   Old `ozo-virt-install.sh:152-157`. **Confirmed** by the unit test
   "REGRESSION VI-1" on 1.0.1: with a guest `guest1` already defined,
   `virt-install` fails "name already in use" and the script calls
   `virsh destroy guest1` and `virsh undefine guest1`. **Fixed**: new
   `ozo-virt-install-guest-exists` (new line 200) refuses before
   `virt-install` runs; if libvirt can't list guests, it refuses too; after
   a failed install it removes the guest only if it exists now (it didn't
   before), with `virsh undefine --nvram` (new lines 451-458). Also
   confirmed live: second run refused, guest UUID unchanged.
2. **No automated test suite** (critical). **Fixed**: 54 unit tests (62 since Contesta's audit fixes, 2026-12-06) and
   two integration sets (see STATUS.md / KNOWLEDGE.md for commands).
3. **(New) The script starts the monolithic `libvirtd` on EL9/EL10 hosts that
   use the modular daemons.** Old lines 91-105: `systemctl is-active
   libvirtd` is false on a default AlmaLinux 10 host (verified on the lab
   VM: `virtqemud.socket` and friends enabled, `libvirtd.service`
   disabled), so the script starts `libvirtd`, and `virtqemud.service` has
   `Conflicts=libvirtd.service`, so the host is switched to the monolithic
   daemon mid-run. **Fixed**: new `ozo-virt-install-check-libvirt` (line 157)
   asks `virsh version` first and starts nothing if libvirt answers; if not,
   it starts `virtqemud.socket` on a modular host and `libvirtd` otherwise.
   Follow-up 2026-12-06 (after Contesta's audit): on a modular host it now
   also starts `virtnetworkd.socket` and `virtstoraged.socket` when
   installed; virt-install fails without them (**Verified**, see
   KNOWLEDGE.md).
   Tests: three in `libvirt-service.bats` (two fail on 1.0.1).
4. **(New) On AlmaLinux 10 the example can't create a guest at all.**
   virt-install 5.1 (EL10) stops with "--osinfo/--os-variant OS name is
   required, but no value was set or detected" for
   `https://repo.almalinux.org/almalinux/10/BaseOS/x86_64/os/` (verified
   live, 2026-12-06; osinfo-db 20260812 has `almalinux10`, but detection
   from this tree failed: **Inferred** cause, not investigated). 1.0.1 has
   no way to pass `--osinfo`. **Fixed** with a backwards-compatible optional
   `VM_OSINFO` setting (unset: no `--osinfo`, as before); the example sets
   `almalinux10`. Operators with existing configs on EL10 must add it; see
   "For the human".

## Should fix

5. Old line 67 calls the undefined `ozo-err`: the missing-disk error was
   never logged. **Confirmed** (test fails on 1.0.1). **Fixed**.
6. Old line 109 logs `${1}` in a function called without arguments:
   "Cannot find/read configuration file ." **Confirmed**. **Fixed**
   (`${CONFIGURATION}`).
7. Old line 176 sends all output to `/dev/null` (also VI-6): the console
   hint, `virsh list` and `virt-install`'s errors were lost. **Confirmed**.
   **Fixed**: messages go to stderr and the journal; `virt-install`'s stderr
   is shown and each line logged at `err`.
8. Unquoted expansions throughout; `which` instead of `command -v`
   (old lines 83, 133, 138, 156-157). **Confirmed** (SC2086). **Fixed**:
   quoted, `command -v`, `virt-install` arguments built as an array.
9. `set -euo pipefail`: **partly applied**. The script uses `set -uo
   pipefail` (new line 14) but not `-e`, deliberately: the validation keeps
   going to report every problem in one run, and every command that can
   fail is checked. The config is sourced with `set +u` so older configs
   that reference unset variables still work.
10. Spec `Requires: bash` only. **Confirmed**. **Fixed**: `coreutils`,
    `/usr/bin/virsh` (file dependency: rpmlint flags `Requires:
    libvirt-client` as `explicit-lib-dependency`), `systemd`, `util-linux`,
    `virt-install`; `Recommends: libvirt-daemon-kvm`.
11. Example config: plain-HTTP `OS_LOCATION` (VI-3), and `OS_KICKSTART`
    names `almalinux-10.0-minimal.cfg`, which **returns 404** at
    repositories.onezeroone.dev (GET, 2026-12-06), so every install from the
    example failed in the installer. **Fixed**: HTTPS, and
    `ozo-almalinux-10-guest-ks.cfg` (served, 200, byte-identical to
    `ozo-kickstart-library`).
12. **(New)** Example `KVM_NETWORK="virbr0"` is the default network's
    *bridge* name; `--network network=` wants the libvirt *network* name
    (`default`). **Inferred** to fail on a stock host (not run live with
    `virbr0`). **Fixed** in the example, with a comment. Existing configs
    are untouched.
13. **(New)** The script was mode 100644 in git (only the RPM's
    `%attr(0700)` made it executable). **Fixed**: index mode 100755.
14. `ozo-rpmbuild.sh`: no shebang; predictable `/var/tmp/<name>-<version>`
    staging (C-1); `OSRELE=10` hard-coded so the signed path is wrong on
    EL9; `[[ -f "$SPECPATH/" ]]` never true; failures ignored (an rpmlint
    error ended the run with exit 0 from `cd -`); `TMPDIR` used as a script
    variable, which changes `mktemp` and other tools' temp location.
    **Confirmed** by reading and shellcheck. **Fixed**: `#!/bin/bash`,
    `set -euo pipefail`, `mktemp -d` with a trap, `OSRELE` from `rpm -E
    %{rhel}` and the RPM path from `rpm -E %{?dist}`, plain `rm -f`, exit 1
    on any failure, assets copied from the script's own directory (works
    from an extracted release tarball with no `.git`; verified by test).
    `LICENSE`, `README.md` and `CHANGELOG.md` are now in the tarball for
    `%license`/`%doc`. Two optional variables for test builds,
    `OZO_RPMBUILD_TOPDIR` and `OZO_RPMBUILD_NOSIGN`; both unset on the build
    hosts, so their behaviour is unchanged.
15. Spec hygiene: `License: GPL` → `GPL-2.0-only`; `%license LICENSE`,
    `%doc README.md CHANGELOG.md`; `%{buildroot}`, `%{_sysconfdir}`,
    `%{_sbindir}`, `install -D -p -m`; `URL:`; `%build` section;
    `%dir %attr(0750,root,root)` for the config directory (C-3);
    `%changelog` entry. **Fixed**.
16. The example config is now `%config(noreplace)`. 1.0.1 shipped it as a
    plain file, so an operator who edited it in place (the README's example
    runs it directly) would lose the edits on upgrade. **Verified** in the
    package test: upgrading 1.0.1 → 1.1.0 keeps the edited file and writes
    `.rpmnew`; erasing keeps `.rpmsave` and the operator's own configs.

## Consider

17. Parse the config as `KEY=value` instead of sourcing it (VI-4 design
    change). **Deferred**: a behaviour change for configs that use shell;
    the human's call.
18. File-backed (qcow2) disks. **Deferred**: a feature; open question for
    the human.
19. Ship `/usr/sbin/ozo-virt-install` as a symlink, so the README's
    command name works. **Deferred**: Commela aligns the README to
    `ozo-virt-install.sh` first; a symlink is the human's call.
20. The library kickstart sets `network --bootproto=dhcp
    --hostname=almalinux`, so the **installed** guest uses DHCP and host name
    `almalinux`, not `VM_IP`/`VM_HOSTNAME` (those apply only during the
    install). **Inferred** from the kickstart text; the full install
    outcome is in STATUS.md. Out of scope here: for `ozo-kickstart-library`
    and the human (an ozo-virt-install-specific kickstart without a
    `network` line, or `network --device=link --bootproto=static` from
    `%pre`).
21. **The example can't finish an install on a BIOS guest.** virt-install
    5.1 on EL10 made a BIOS (SeaBIOS, q35) guest for `--osinfo almalinux10`,
    and the library kickstart partitions for UEFI only (`/boot/efi`, no
    `biosboot`), so Anaconda stops at "Installation Destination: Error
    checking storage configuration ... create a 1MiB 'biosboot' partition"
    and waits for input. **Verified** live 2026-12-06 (serial console). The
    script succeeds (it returns once the installer starts), so the operator
    only sees it on the console. Fix options for the human: `reqpart` in the
    kickstart instead of the fixed `/boot/efi` line (creates whichever the
    firmware needs; ozo-kickstart-library), and/or a new optional
    ozo-virt-install setting for UEFI (`--boot uefi`). **Deferred**: not
    done this cycle (the first is another repo; the second is a new feature
    the human hasn't asked for).
22. `--extra-args` can't be extended by operators (e.g. `inst.sshd` for
    debugging). Not added (it would reopen VI-5).

## rpmlint on the RPM

Built RPM, EL9 and EL10: `non-standard-dir-perm .../conf.d 750`,
`non-readable` and `non-standard-executable-perm .../ozo-virt-install.sh 700`
are **errors by rpmlint's default policy but deliberate** (root-only tool;
1.0.1 had the same 0700). The package test fails on any other error.
Warnings: `no-manual-page-for-binary` (Commela could write one),
`invalid-url Source0` (local tarball), and on EL9 only `invalid-license
GPL-2.0-only` (EL9's rpmlint predates SPDX identifiers; correct per Fedora
policy).

## PaulBlart's findings (REVIEW-2026-12-06-SECURITY.md)

| ID | Status | Where / test |
|---|---|---|
| VI-1 High | **Fixed** | Must fix 1; unit and live tests |
| VI-2 Medium | **Fixed**: refuses mounted/swap (device or partition), holders other than plain partitions (LVM, dm-crypt, RAID, multipath), `LVM2_member`/`linux_raid_member` signatures, a disk in any guest's `domblklist`, and an `lsblk` failure. Plain partitions from an old guest are allowed. | `ozo-virt-install-check-disk` (new line 212); `disk-safety.bats`; live test "disk used by another guest" |
| VI-3 Medium | **Fixed**: example HTTPS; warning for `http:`, `ftp:`, `nfs:` sources (not a refusal) | `config-validation.bats` |
| VI-4 Low | **Partly fixed**: a **warning** (not a refusal) when the config isn't owned by root or is group/other-writable; README "don't grant through sudo". Refusing would stop existing configs with loose modes, so that's left for the human. | `ozo-virt-install-check-configuration-file`; tests |
| VI-5 Low | **Fixed**: strict patterns for host name, IPv4 addresses, netmask or prefix, nameserver (IPv4 or IPv6), interface name, MAC, memory, CPUs; no commas/spaces in network, model, disk; no spaces in location, kickstart, CPU, OS name; argument array. `VM_MEMORY`/`VM_CPUS` still accept virt-install sub-options after a leading number (`2,maxvcpus=4`), which can't inject anything as one array element. | `ozo-virt-install-validate-values`; 20 bad and 8 good values tested |
| VI-6 Low | **Fixed** | Should fix 7 |
| C-1 Medium | **Fixed** (`mktemp -d`, trap). Not `git archive`: the human builds from an extracted tarball with no `.git`. | Should fix 14; `rpmbuild.bats` |
| C-2 Medium | **Deferred** to Commela (`SECURITY.md`) and the human (enable private reporting). | — |
| C-3 Low | **Fixed** (`%dir %attr(0750)`); licence settled as GPL-2.0-only. | Should fix 15 |
| kickstart | Out of scope (ozo-kickstart-library, the human's call). Example now names the served kickstart. | Consider 20 |
