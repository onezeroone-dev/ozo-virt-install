# Status: resume here

**Update 2026-12-06 (Linny, fixes for Contesta's test audit, REVIEW-2026-12-06-TESTS.md):** uncommitted on `development` for the consultant to commit. All seven findings addressed: block-device test seam (unit suite now 62 tests, none skip, runs as non-root in a clean container); `OZO_VI_UNDER_TEST`/`OZO_VI_TEST_BLOCKDEV`; live serial-console test now reads the console; `partx` asserted; opted-in live run fails (not skips) without root, `/dev/kvm` or virt-install; new tests for modular start failure, `--nvram`, `err` level, undefine failure. Script: on a modular host the libvirt check now also starts `virtnetworkd.socket` and `virtstoraged.socket` (virt-install fails without them, verified). Tests: unit 62/62 on Alma 10, Debian 13 and a non-root `debian:13` container; live 4/4 + 1 opt-in skip; package 48 ok on EL9 and EL10. Next: Contesta reruns her official run (the script changed), Commela checks the README sentences touched.

**Update 2026-12-06 (Linny, pre-audit pass, after Commela's docs commit):** uncommitted changes on `development` for the consultant to commit; see the top LOG.md entry. `ozo-rpmbuild.sh` test switches are now the same in all four OZO Systems Automation repos (`OZO_RPMBUILD_TOPDIR`, `OZO_RPMBUILD_NOSIGN=1`; see KNOWLEDGE.md). Next: Contesta's official audit and run.

Last updated: 2026-12-06 (Linny, development cycle to 1.1.0; the consultant
commits)

Version **1.1.0** is on `development`, not yet merged or released. M2 (code
review) is done: [REVIEW-2026-12-06-CODE.md](REVIEW-2026-12-06-CODE.md), with
PaulBlart's [REVIEW-2026-12-06-SECURITY.md](REVIEW-2026-12-06-SECURITY.md).
All confirmed must and should fixes are in, plus PaulBlart's VI-1, VI-2,
VI-3, VI-5, VI-6, C-1 and C-3; VI-4 as a warning only. Minor bump because two
optional settings were added (`VM_CPU`, `VM_OSINFO`); unset, they change
nothing.

Tests (all **Verified** 2026-12-06 on the OZO Linux Lab):

- `bats tests/unit/`: 62/62 pass on Debian 13 and AlmaLinux 10 (54 at
  the time of this entry). On 1.0.1 code, 30 of 62 fail (33 of 54 then) (including the destroy-existing-guest regression test).
- `OZO_VI_INTEGRATION=1 bats tests/integration/live-kvm.bats` on
  `ozo-lab-alma10` (nested KVM): 4/4 pass, optional full install skipped.
  The full install was tried: it stops in Anaconda (see Next steps 2).
- `OZO_VI_INTEGRATION=1 bash tests/integration/package-test.sh <1.0.1 tree>`:
  EL9 and EL10 containers, all checks pass (EL9 run before the last
  rpmlint allowlist addition, which only affects EL10).
- Contesta hasn't audited or run the suite yet.

## Blocker

None.

## Next steps

1. Contesta: audit and run the suite (M4); then Commela's pass (M3): README
   accuracy, comments, `SECURITY.md` (C-2), `## Acknowledgements`.
2. **The human:** the library kickstart can't install on a BIOS guest, and
   virt-install 5.1 makes BIOS guests for `almalinux10` (review item 21).
   Choose: `reqpart` in `ozo-kickstart-library`'s
   `ozo-almalinux-10-guest-ks.cfg`, and/or a new optional UEFI setting here.
   Then rerun the live test with `OZO_VI_FULL_INSTALL=1`.
3. **The human:** existing configs on EL10 need `VM_OSINFO="almalinux10"`
   (virt-install 5.1 can't detect the OS); EL9 hosts may need it too.
   Release notes should say so.
4. **The human:** VI-4: refuse (not just warn about) configs not owned by
   root or writable by others? It would stop existing configs with loose
   modes, so it wasn't done.
5. Enable GitHub private vulnerability reporting (C-2).
6. Merge and release with `merge-release` once Contesta and Commela are done;
   build on both RPMBuild hosts (`bash ozo-rpmbuild.sh`, unchanged steps).

## Done but unverified

- `ozo-rpmbuild.sh` with signing on the real build hosts (tests stub
  signing; `OZO_RPMBUILD_NOSIGN` and `OZO_RPMBUILD_TOPDIR` are unset there,
  so behaviour is as before apart from exit 1 on failure).
- `KVM_NETWORK="virbr0"` failing on a stock host (Inferred).
- Whether the kickstart's `network --bootproto=dhcp --hostname=almalinux`
  overrides `VM_IP`/`VM_HOSTNAME` in the installed guest (needs a finished
  install).

## Open questions

- **Settled 2026-12-06:** the old example kickstart URL
  (`almalinux-10.0-minimal.cfg`) is a 404; the example now uses
  `ozo-almalinux-10-guest-ks.cfg` (served, identical to the library).
- **EL9 build (recorded):** the README gives EL9 install steps, but
  `ozo-rpmbuild` has only an el10 SRPM. The package now builds, installs,
  upgrades and erases cleanly on EL9 (container test, 2026-12-06);
  publishing it is the human's step on the AlmaLinux 9 RPMBuild host.
- Should the tool support file-backed disks (qcow2), or only block devices
  as now?
- Ship `/usr/sbin/ozo-virt-install` as a symlink to match the README's
  command name? (Commela aligns the README to `ozo-virt-install.sh` first.)
- Resolved 2026-12-06: the LICENSE had the FSF's old street address (EL10
  rpmlint `incorrect-fsf-address`). Lawra replaced it with the current GPLv2
  text; an EL10 rebuild no longer reports it, and the package test's
  allow-list entry is gone.
