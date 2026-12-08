# Test audit and official run: ozo-virt-install 1.1.0 (2026-12-06)

Auditor: Contesta. Branch `development` at `9472008`, working tree clean.
Tests written by Linny.

**Verdict: Green and sound** in the lab. Every suite passed; the VI-1 tests
fail on 1.0.1 for the right reason. Main risk: on a machine with no
block-device node (any container or CI runner) 41 of 55 unit tests skip and
the run still exits 0.

## The run

| Suite | Command (from `/root/work/ozo-virt-install`) | Host | Exit | Result |
|---|---|---|---|---|
| Unit | `bats tests/unit/` (as root) | `ozo-lab-alma10` (AlmaLinux 10.3, bash 5.2.26, Bats 1.11.1, ShellCheck 0.10.0) | 0 | 55/55 pass, 0 skip |
| Unit | `bats tests/unit/` (as root) | `ozo-lab-debian13` (Debian 13, bash 5.2.37, Bats 1.11.1, ShellCheck 0.10.0) | 0 | 55/55 pass, 0 skip |
| Unit, clean machine | `bats tests/unit` as non-root in a `debian:13` container | container on Alma | 0 | 55 "ok", **41 of them skipped** ("no block device node found under /dev") |
| Live KVM | `OZO_VI_INTEGRATION=1 bats tests/integration/live-kvm.bats` (nested KVM, libvirt 12.5.0, virt-install 5.1.0) | Alma | 0 | 4/4 pass, 1 skip (full install, opt-in, known to fail for the kickstart reason; not run as instructed), 19 s |
| Test build | `OZO_RPMBUILD_TOPDIR=<scratch> OZO_RPMBUILD_NOSIGN=1 bash ozo-rpmbuild.sh` | Alma | 0 | 1.1.0 el10 RPM |
| Package | `OZO_VI_INTEGRATION=1 bash tests/integration/package-test.sh <1.0.1 tree>` (tree from `git archive 0a9aa9c`; identical to the existing `/root/work/ozo-virt-install-old`) | Alma podman, `almalinux:9` and `almalinux:10` | 0 | 24/24 checks per image |

Lab left as found: no guests (`virsh list --all` empty), no loop devices,
`/var/lib/libvirt/images/ozotest-vi` removed (`cirros.qcow2` there predates
this run and was left alone).

## Fails on the old code? (spot check)

Copied the repo to a scratch directory on Alma and replaced the script with
`0a9aa9c:ozo-virt-install.sh` (1.0.1; the helper has no override variable):

- "REGRESSION VI-1: an existing guest of the same name is never destroyed or
  undefined": **fails**; the recorded calls show 1.0.1 running `virsh destroy
  guest1` and `virsh undefine guest1` after `virt-install` reported the clash.
  Right reason.
- The two other VI-1 tests also fail on 1.0.1.

Linny's claim holds for the destroy-existing-guest bug. The live test
"REGRESSION VI-1" confirms the same on real libvirt (UUID unchanged).

## Findings

1. **Fragile (silent skips)** `tests/unit/test_helper.bash:191`: without a
   block-device node in `/dev` the whole helper-based suite skips and bats
   exits 0. **Verified** in a container: 41 of 55 skipped, exit 0. It also
   means the unit suite runs the real script, as root on the lab VMs, against
   a real device node (`/dev/loop0` or `/dev/sda`), relying on every stub
   being found first on PATH. Fix: a test seam for the block-device check
   (for example an environment variable naming the check, or a stub-friendly
   `test -b` wrapper) pointing at a fake path, so no real device is involved
   and nothing skips; failing that, make "no block device" a failure, not a
   skip. Linny.
2. **Hollow (name claims more)** `tests/integration/live-kvm.bats:103`
   "the installer is booting (serial console shows the kernel)": checks only
   that vCPU time passes 5 s. Either read the serial console (for example
   `virsh console` with a timeout, or a `<serial type='file'>` log) and look
   for the kernel banner, or rename it. Linny.
3. **Hollow (swallowed)** `tests/integration/live-kvm.bats:164`:
   `partx -s "${LOOPDEV}" || true` under the comment "The disk now holds the
   installed system's partitions" asserts nothing. Opt-in and currently known
   to fail earlier, so low priority: assert `partx` succeeds and lists the
   expected partitions once the kickstart is fixed. Linny.
4. **Missing:** a way to run the unit suite against another copy of the
   script (`SCRIPT` is fixed at `tests/unit/test_helper.bash:17`; the other
   three repos have `OZO_*_UNDER_TEST`/`OZO_TEST_SCRIPT`). Makes "fails on the
   old code" checks repeatable. Linny.
5. **Missing** (small): libvirt start fails on a modular host (only the
   generic "can't be reached or started" case is tested); `virsh undefine` is
   given `--nvram` (asserted only as "virsh undefine ... guest1"); the
   `err` level of logged `virt-install` errors (asserted only that the text is
   logged). Linny.
6. **Note** `tests/integration/live-kvm.bats:31-34`: opted in but not root, or
   no `/dev/kvm`, skips everything with exit 0; should fail once opted in.
   Linny.
7. **Note:** `REVIEW-2026-12-06-CODE.md` item 2 says 54 unit tests; there
   are 55 (KNOWLEDGE.md is right). Linny.

## Documented commands

- README and KNOWLEDGE.md unit, live, package and test-build commands work as
  written. KNOWLEDGE.md's `git archive` recipe for the old tree works.
- "No KVM host and no root" for the unit tests is true only on a machine with
  some block-device node in `/dev` (finding 1); say so in the README until the
  seam exists (Linny, then Commela).

## What I read

In full: every file under `tests/`, README "Testing", KNOWLEDGE.md,
REVIEW-2026-12-06-CODE.md; the script sampled around validation, libvirt
checks and cleanup. Not read: security and licence reviews. Not checked:
signing on the real build hosts.

## Final run (Contesta, 2026-12-06)

Branch `development` at `075a380`, working tree clean. Re-audit of Linny's
fixes (commit `064fafe`; recorded in LOG.md, not in a section here),
including the socket-start script change and
`ozo-virt-install-is-block-device`.

**Verdict: Green and sound.** Every suite passed; the unit suite now runs
fully as non-root in a container with no block devices (0 skips), and the
console test reads the real serial console. One fragile test in the
documented old-code mode (below).

| Suite | Command | Host | Exit | Result |
|---|---|---|---|---|
| Unit | `bats tests/unit` (root) | `ozo-lab-alma10` | 0 | 62/62, 0 skip |
| Unit | `bats tests/unit` (root) | `ozo-lab-debian13` | 0 | 62/62, 0 skip |
| Unit, clean machine | `bats tests/unit` as non-root in `debian:13` (`/dev` has no block nodes) | podman on Alma | 0 | 62/62, **0 skip** (was 41 skipped) |
| Live KVM | `OZO_VI_INTEGRATION=1 bats tests/integration/live-kvm.bats` | Alma (nested KVM) | 0 | 4/4 + 1 skip (full install, opt-in, not run as instructed), 15 s |
| Live, opted in as `nobody` | same | Alma | 1 | `setup_file` fails, 0 skip (as intended) |
| Package | `OZO_VI_INTEGRATION=1 bash tests/integration/package-test.sh <v1.0.1 tree>` (`git -c core.autocrlf=false archive v1.0.1`) | Alma podman, EL9 and EL10 | 0 | 48 ok (24 per image) |

The serial-console test matched the kernel banner (`[ 0.000000] Linux
version 6.12.0-264.16.1.el10_3.x86_64 ...`, seen with
`--show-output-of-passing-tests`). Finding 2 fixed.

Checks against other code (scratch copies on Alma, via `OZO_VI_UNDER_TEST`):

- Pre-fix script (`91551e5`) with `OZO_VI_TEST_BLOCKDEV=/dev/sda`: 4 fail,
  the three new socket tests plus "the real block-device check is a plain
  -b test" (the old script has no such function). Right reasons.
- `v1.0.1` with `OZO_VI_TEST_BLOCKDEV=/dev/sda`: 30 fail, including the
  three VI-1 tests. 0 skips.
- Current script with the block-device check disabled (`if false`): "a
  VM_DISK that isn't a block device is logged and refused" fails. The seam
  doesn't hide the check.

Remaining:

1. **Fragile** `tests/unit/config-validation.bats:127` ("the real
   block-device check refuses a regular file, a character device and a
   missing path") loops over `${BLOCKDEV}`, which is a real block device
   when `OZO_VI_TEST_BLOCKDEV` is set. **Verified:** the **current** script
   with `OZO_VI_TEST_BLOCKDEV=/dev/sda` (the README's old-code command)
   fails this test (exit 1, 1 of 62). So every old-code check reports one
   false failure, and KNOWLEDGE.md's "30 fail against 1.0.1" and "the three
   new socket tests fail" counts include such extras. Fix: use a dedicated
   regular file (for example `"${BATS_TEST_TMPDIR}/regular-file"`), not
   `${BLOCKDEV}`. Linny.
2. **Note:** nothing tests that the real check *accepts* a block device
   (only the `declare -f` text check guards it). Fine in a container; on
   the lab VMs a test using `OZO_VI_TEST_BLOCKDEV` or a found node could
   add it. Low priority. Linny.
3. **Note:** finding 3 (`partx` asserted) is in the opt-in full-install
   test, not run here; read only.
4. **Note:** as in ozo-znap-and-zhip, no "Fixes" section here from Linny;
   the record is LOG.md and the commit.

Lab left as found: no guests, no loop devices,
`/var/lib/libvirt/images/` holds only the earlier `cirros.qcow2`.
