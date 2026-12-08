# Session log

Newest first. Use 3–6 lines per session.

## 2026-12-07 (release 2.0.1)

Agents: the consultant (merge-release).

- Squash-merged PR #4 into `main` (3efe33c) and released [v2.0.1](https://github.com/onezeroone-dev/ozo-virt-install/releases/tag/v2.0.1), approved by the human. `development` rebuilt from the new `main`.
- Next: the human builds and publishes the RPMs (STATUS step 0).

## 2026-12-07 (2.0.1: doc-directory modes)

Agents: the consultant (coordination, handoff), Linny (fix, built-RPM lint, regression test), Commela (wording), Contesta (official run and audit).

- The published 2.0.0 RPM had 0775 doc and licence directories (default ACL on the build hosts' `/srv/rpmbuild`); rpmlint missed it because only the spec was linted. Fixed as ozo-rdiff-backup 2.0.1 did (D10); version 2.0.1.
- Contesta: Green and sound (unit 100/100; package test 70 checks on EL10 and EL9).

## 2026-12-07 (release 2.0.0)

Agents: the consultant (merge-release).

- Squash-merged PR #3 into `main` (20ff587) and released [v2.0.0](https://github.com/onezeroone-dev/ozo-virt-install/releases/tag/v2.0.0), approved by the human. `development` rebuilt from the new `main`.
- Next: build the RPMs on both RPMBuild hosts (STATUS).

## 2026-12-07, later (the human's answers to the open questions; consultant's handoff)

Agents: the consultant (coordination, commits, package reruns), Linny (UEFI, qcow2, link, kickstart fix, test fixes), Commela (docs pass, 2.0.0 renumbering), Contesta (audit, official run, UEFI + qcow2 full install).

- Done: the human's decisions D3-D8 (log tag; refuse unsafe configs; VM_BOOT uefi; qcow2 disks; /usr/sbin link; 2.0.0).
- Contesta: Green (unit 94, package EL9/EL10, live UEFI + qcow2 7/7); her findings 2, 3 and 7 fixed (unit 96). The renumbering broke the package test's hard-coded version; it now reads the spec (consultant); package rerun passes.
- Nothing merged or released; open questions for the human are in STATUS.md.

## 2026-12-07 (the human's cross-repo decisions)

Agents: the consultant (changes, commits), Contesta (audit and official run).

- The human decided: rename the log tags, refuse unsafe configuration files in every tool, and say "no Debian package yet". The log tag is now `ozo-virt-install` (D3); `journalctl -t` finds it; README, CHANGELOG and spec updated.
- An unsafe configuration file is now refused, not warned about (D4); README says "no Debian package yet". Contesta's V1–V3 gaps in the VI-4 tests closed (exact logged lines, 0664 and 0646, stat failure not sourced); her surviving mutants now fail.
- New unit test fails on the previous code. Contesta: units 64/64 on AlmaLinux 10 and Debian 13, journal-reading integration tests rerun; **Green and sound**.

## 2026-12-06 (development cycle to 1.1.0; consultant's handoff)

Agents: the consultant (coordination, commits), Linny (lab set-up, review, tests, fixes), PaulBlart (security review), Lawra (licence review), Commela (docs pass), Contesta (test audit and final run).

- The human approved the onboarding plan and asked for review, failing tests and fixes in one cycle, working independently (D2); no live deployments exist.
- Added `.gitattributes` (`* text=auto eol=lf`): the Windows checkout had turned LF into CRLF.
- Sequence: PaulBlart review → Linny review, tests, fixes → Lawra → Commela → Linny lab-verifies README claims and unifies `ozo-rpmbuild.sh` switches → Contesta audit → Linny fixes her findings → Contesta final run: Green and sound.
- Not released; see STATUS.md for the release steps and the human's open questions.

## 2026-12-06 (fixes for Contesta's test audit)

Agents: Linny (for the consultant).

- Unit suite: new `ozo-virt-install-is-block-device` in the script (plain `[[ -b ]]`, behaviour unchanged), replaced by the tests' runner so a fake path stands in; no skips, no real device, non-root in a clean container. `OZO_VI_UNDER_TEST` and `OZO_VI_TEST_BLOCKDEV` for old-code checks. New tests: modular start failure, sockets started but no answer, `--nvram`, `err` level of virt-install lines, undefine failure, the real block-device check.
- Script fix: modular host also starts `virtnetworkd.socket` and `virtstoraged.socket` (if installed); verified in a systemd `almalinux:10` container that virt-install fails without each. Three new tests fail on the pre-fix script.
- live-kvm: serial-console test reads the pty (caught the kernel banner); `partx` asserted; opted-in prerequisites fail instead of skipping (checked as `nobody`: exit 1).
- Tests: unit 62/62 (Alma 10, Debian 13, non-root `debian:13` container; 0 skips); live 4/4 + 1 opt-in skip; package 48 ok (EL9, EL10, from 1.0.1).

## 2026-12-06 (pre-audit pass, after Commela's docs rewrite)

Agents: Linny (for the consultant).

- Pre-audit pass. Checked fresh `dnf install libvirt` in systemd-booted `almalinux:9` and `almalinux:10` containers: sockets enabled by preset but not started, so `virsh version` fails until they're started or the host reboots; `libvirt` doesn't pull `qemu-kvm`. README Prerequisites now installs `qemu-kvm` and starts the modular sockets (exact command), verified to make `virsh version` exit 0 on both.
- KNOWLEDGE: fixed the stale `journalctl -t` claim (finds nothing; use `-g` or `SYSLOG_FACILITY=16`, verified on EL10 and Debian 13) and the `libvirtd running` wording.
- `ozo-rpmbuild.sh` switches unified across the four repos: `OZO_RPMBUILD_NOSIGN=1` skips signing (only the value `1`), `_topdir` always passed (default `/srv/rpmbuild`, same as the build hosts' `~/.rpmmacros`), `SOURCES`/`SPECS` created if missing, RPM path from `%{dist}`. Here: `_topdir` now always passed (was only when overridden); new unit test that other NOSIGN values still sign.
- Tests: unit 55/55 on Alma 10 and Debian 13; `package-test.sh` all checks pass on EL9 and EL10 (1.0.1 to 1.1.0). live-kvm not rerun (script unchanged).

## 2026-12-06 (after Lawra's licence review)

Agents: Linny (for the consultant).

- Rebuilt the RPM on `ozo-lab-alma10` (EL10, rpmlint 2.8.0, unsigned) with Lawra's current GPLv2 LICENSE: `incorrect-fsf-address` is gone.
- Removed the FSF allow-list from `tests/integration/package-test.sh`; spec `%changelog` 1.1.0: `Security:` lines and `VM_OSINFO`; KNOWLEDGE, STATUS, SOURCES updated. Spec Version unchanged.
- Tests after the licence and header changes: unit 54/54 on Alma 10 and Debian 13; `package-test.sh` 48 ok in `almalinux:9` and `almalinux:10` (1.0.1 → 1.1.0), rpmlint check passes without the FSF allow-list.

## 2026-12-06 (development cycle to 1.1.0)

Agents: the consultant, Linny (PaulBlart's security review earlier the same day).

- M2 review written (REVIEW-2026-12-06-CODE.md). Confirmed the destroy-existing-guest bug with a failing unit test; found two more must-fixes: 1.0.1 starts `libvirtd` on modular-daemon EL9/EL10 hosts, and virt-install 5.1 on EL10 can't create a guest from the example without `--osinfo`. The example's kickstart URL was a 404.
- Wrote the test suite (54 unit tests; 33 fail on 1.0.1), live KVM tests on nested KVM in the OZO Linux Lab, and an EL9/EL10 container package test (install, upgrade from 1.0.1, erase).
- Fixed everything confirmed, plus PaulBlart's VI-1, 2, 3, 5, 6, C-1, C-3 (VI-4 as a warning). Version 1.1.0: new optional `VM_CPU` and `VM_OSINFO` settings.

## 2026-12-05 (OZO Linux Lab ready)

Agents: the consultant.

- Orchestrator-level side quest, no work on this repo itself: the human declared the OZO Linux Lab ready, and Linny has root on both lab VMs by key. STATUS.md's note on the lab was updated to match (it had said "forthcoming").

## 2026-12-04

- Agents: consultant, Linny
- Onboarding: Linny read the script, config, spec and build script, and created `agents-documentation/` and the onboarding plan.
- Found: failure cleanup can destroy an existing guest of the same name; undefined `ozo-err`; empty `${1}` in a log message; all output discarded; thin `Requires:`. No automated tests (critical).
- No code changed. Next: M2 code review and a Bats test that proves the cleanup bug.
