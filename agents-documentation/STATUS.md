# Status: resume here

Last handoff: 2026-12-07

Version **2.0.0** was released on 2026-12-07 ([v2.0.0](https://github.com/onezeroone-dev/ozo-virt-install/releases/tag/v2.0.0); PR #3, 20ff587). It
was prepared as 1.1.0; the human renumbered it 2.0.0 on 2026-12-07 (D8).
Existing configurations keep working.

- **2026-12-06 cycle (D2):** review, first test suite, every confirmed bug
  fixed; the serious one: a name clash no longer destroys and undefines the
  existing guest. In-use block devices refused; modular libvirt sockets;
  errors logged; `VM_CPU` and `VM_OSINFO`. Reviews:
  [CODE](REVIEW-2026-12-06-CODE.md), [SECURITY](REVIEW-2026-12-06-SECURITY.md),
  [LICENCE](REVIEW-2026-12-06-LICENCE.md), [TESTS](REVIEW-2026-12-06-TESTS.md).
- **2026-12-07, the human's decisions (Linny):** log tag `ozo-virt-install`
  (D3); unsafe configuration files refused (D4); `VM_BOOT="uefi"` (D5; no
  `bios` value, which fails on EL10's libvirt; unset is BIOS as before);
  qcow2 file disks under `/var/lib/libvirt/images` with `VM_DISK_SIZE` (D6);
  `/usr/sbin/ozo-virt-install` link (D7). The kickstart library's guests now
  use `reqpart` (its D17), so full installs work on BIOS and UEFI.

**Contesta's official run (2026-12-07): Green.** Unit 94/94 on AlmaLinux
10, Debian 13 and a clean non-root container; package test EL9 and EL10
(link and `qemu-img` checks); live full install UEFI + qcow2 7/7 (ESP made
by `reqpart`, checked by hand). Linny's earlier full installs: BIOS + qcow2
and UEFI + loop device, 7/7 each. Her findings 2 (hollow `VM_DISK_SIZE`
format test), 3 (cleanup sparing another guest's file) and 7 are fixed and
proven against her mutants: unit 96/96 on both VMs. After the renumbering
the package test's hard-coded version was replaced by the spec's; package
test passes on EL9 and EL10.

## Blocker

None. The RPM build waits on the human (steps 1 and 2).

## Next steps

0. **Packaging defect in the published 2.0.0 RPM (found 2026-12-07):**
   `/usr/share/doc/ozo-virt-install` and `/usr/share/licenses/ozo-virt-install` are packaged
   0775 (`rpm -qlvp` on the published EL10 RPM). Cause: the build host's
   deliberate default ACL on `/srv/rpmbuild`, and the spec has no
   `%defattr`. rpmlint didn't catch it because `ozo-rpmbuild.sh` lints only
   the spec, not the built RPM. Fix as ozo-rdiff-backup 2.0.1 (D9): add
   `%defattr(-,root,root,0755)` as the first line of `%files` (the team
   standard, `claude/knowledge/linux-pitfalls.md`), lint the built RPM too,
   add the default-ACL regression test, release 2.0.1. Awaiting the human's
   go-ahead. The human builds by pulling `main` and running
   `./ozo-rpmbuild.sh`.

1. **Kickstart fix:** merged to ozo-kickstart-library's `main` on
   2026-12-07 (PR #3). Wait for the human to confirm the web server has
   pulled it; until then the published guest kickstart works only with
   `VM_BOOT="uefi"`.
2. **Build the RPMs:** download and extract the v2.0.0 release tarball on
   each RPMBuild host (EL9 and EL10) and run `bash ozo-rpmbuild.sh` (first real
   run of the rewritten script and its signing path: watch the first one).
   Copy the spec to `~/Git/Orchestrator/ozo-rpmbuild/SPECS/`.
3. **Linny, small (Contesta's finding 9):** in qcow2 mode the live full
   install only checks the file size; assert `/boot/efi` through
   `virsh domfsinfo` when `OZO_VI_BOOT=uefi`.

## Done but unverified

- `ozo-rpmbuild.sh` with signing on the real build hosts.
- A full install on a physical KVM host (nested only), and BIOS with a block
  device (each half covered separately).
- Which edk2 variant `--boot uefi` picks: Contesta saw the OVMF secboot
  loader on Alma 10.

## Open questions

None. Answered by the human on 2026-12-07 (D9).
