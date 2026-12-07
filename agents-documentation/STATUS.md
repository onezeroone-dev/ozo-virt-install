# Status: resume here

Last handoff: 2026-12-07

Version **2.0.0** is finished on `development`, not merged or released. It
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

None. Release waits on the human (steps 1 and 2).

## Next steps

1. **Publish the kickstart fix first:** merge ozo-kickstart-library's
   `development` to `main` (that publishes it). Until then the published
   `ozo-almalinux-10-guest-ks.cfg` works only with `VM_BOOT="uefi"`.
2. **Release:** run `merge-release` (2.0.0), then build on both RPMBuild
   hosts with `bash ozo-rpmbuild.sh` (first real signing run: watch it).
   Release notes: EL10 configs need `VM_OSINFO="almalinux10"` (they never
   worked under 1.0.1 without it, so say so plainly); switch `OS_LOCATION`
   and `OS_KICKSTART` to `https://`; configuration files must be root-owned.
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

- The installed guest's network comes from the kickstart (DHCP, host name
  `almalinux`), not `VM_IP`/`VM_HOSTNAME` (Verified 2026-12-07). Should the
  guest kickstarts or ozo-virt-install carry the static address into the
  installed system?
- Commela added a short "Upgrading to 2.0.0" section to the README (it had
  no upgrade note). Keep it?
