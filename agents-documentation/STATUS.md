# Status: resume here

Last handoff: 2026-12-07

Version **1.1.0** is finished on `development`, not merged or released. The
2026-12-06 cycle (decision D2) did the M2 review, fixed every confirmed bug
and PaulBlart's this-cycle security items, added the first test suite, and
had Lawra (licence), Commela (docs, `SECURITY.md`) and Contesta (tests)
review it. The serious bug is fixed: a name clash no longer destroys and
undefines the existing guest. Also fixed: in-use block devices are refused;
modular libvirt hosts (EL9/EL10) get `virtqemud`, `virtnetworkd` and
`virtstoraged` sockets started instead of `libvirtd`; errors are logged.
Minor bump for two optional settings, `VM_CPU` and `VM_OSINFO` (EL10 needs
`VM_OSINFO="almalinux10"`). Reviews: [CODE](REVIEW-2026-12-06-CODE.md),
[SECURITY](REVIEW-2026-12-06-SECURITY.md),
[LICENCE](REVIEW-2026-12-06-LICENCE.md), [TESTS](REVIEW-2026-12-06-TESTS.md).

**Contesta's final run (2026-12-06): Green and sound.** Unit 62/62 on
AlmaLinux 10, Debian 13 and a clean non-root container (0 skips); live KVM
4/4 on the nested lab VM (full install opt-in, skipped); package test on
EL9 and EL10 (1.0.1 → 1.1.0) passes. Commands: README "Testing" and
KNOWLEDGE.md.

**2026-12-07 (the human's decisions):** log tag renamed to `ozo-virt-install` (D3);
an unsafe configuration file is now refused, not warned about (D4); the
README says "no Debian package yet". Unit 64/64 on AlmaLinux 10 and
Debian 13; the three new VI-4 tests fail on the previous code. Live KVM and
package tests not rerun (only the config check and the tag changed).
Contesta audited and reran them: **Green and sound**.

## Blocker

None. Release waits on the human (steps 2 and 3).

## Next steps

1. **Linny, test follow-ups from Contesta's final run** (none blocks a
   release): `tests/unit/config-validation.bats:127` loops over
   `${BLOCKDEV}`, a real device whenever `OZO_VI_TEST_BLOCKDEV` is set, so
   every old-code check reports one false failure: use a dedicated regular
   file, then correct the old-code counts in KNOWLEDGE.md. Nothing tests that
   the real check *accepts* a block device (only the `declare -f` text check).
2. **The human:** full guest installs fail because the library's
   `ozo-almalinux-10-guest-ks.cfg` is UEFI-only and virt-install 5.1 makes
   BIOS guests. Choose `reqpart` in ozo-kickstart-library (noted in its
   STATUS) and/or a new optional UEFI setting here; then run
   `OZO_VI_FULL_INSTALL=1` live test on `ozo-lab-alma10`.
3. **Release:** run `merge-release` (1.1.0). Release notes must say existing
   EL10 configs need `VM_OSINFO="almalinux10"` and should switch
   `OS_LOCATION`/`OS_KICKSTART` to `https://`. Then copy the spec to
   `~/Git/Orchestrator/ozo-rpmbuild/SPECS/` and build on both RPMBuild hosts
   with `bash ozo-rpmbuild.sh` (first run of the rewritten script and its
   signing path on the real hosts: watch it).

## Done but unverified

- `ozo-rpmbuild.sh` with signing on the real build hosts.
- A full script run on a real host not rebooted since libvirt was installed
  (the socket start was verified in a systemd container).
- Whether the kickstart's `network --bootproto=dhcp --hostname=almalinux`
  overrides `VM_IP`/`VM_HOSTNAME` in the installed guest (needs a finished
  install; Inferred).

## Open questions

- File-backed (qcow2) disks, or block devices only as now?
- Ship `/usr/sbin/ozo-virt-install` as a symlink to the `.sh` command?
