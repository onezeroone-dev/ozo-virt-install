# Decisions

Append-only. Newest at the bottom. To change a decision, add a new entry that
supersedes the old one, and note that in the old entry.

## D1: Work on branch development for onboarding (2026-12-04)

- **Decision:** Onboarding work (agent documentation, then review and fixes) happens on the `development` branch. Agents don't commit or push; the consultant commits after review.
- **Alternatives:** Working directly on `main`; a separate onboarding branch per agent.
- **Why:** Decided by the human on 2026-12-04. Keeps `main` as the published state while the project is reviewed, and fits the human's habit of squash-merging feature branches.
- **Revisit if:** The human changes branching practice for these repos.

## D2: Review, failing tests and fixes in one cycle (2026-12-06)

- **Decision:** Plan variant 1 was already selected; the human set the scope for today's cycle. The team reviews, writes tests that fail on today's
  bugs, and fixes them in the same development cycle, working independently
  without waiting for the human to read the review first. Version bumps:
  +0.0.1 for fixes only, +0.1.0 if backwards-compatible features are added.
  All work goes to the published `development` branch, so any change can be
  rolled back from git history (the cycle started at `5142ead`).
- **Alternatives:** Review only, with fixes after the human reads the findings
  (the plan's original wording).
- **Why:** Decided by the human on 2026-12-06. No live deployments exist (the
  human, 2026-12-06), so fixes carry no risk to running systems and no
  interim stopgaps are needed.
- **Revisit if:** A fix changes what operators see in a way the human hasn't
  approved; raise it rather than shipping it.
- **Note (2026-12-07):** For this cycle's release, the version-bump rule is
  overridden by D8: the release is 2.0.0, not 1.1.0.

## D3: Log tag `ozo-virt-install` instead of `OZO Virt-Install` (2026-12-07)

- **Decision:** The syslog tag is the package name, `ozo-virt-install`. Message texts
  are unchanged.
- **Alternatives:** Keep the old tag and document `journalctl -g` (the
  2026-12-06 state).
- **Why:** Decided by the human on 2026-12-07, for all four OZO Systems
  Automation tools. The old tag contains a space, so journald never set
  `SYSLOG_IDENTIFIER` and `journalctl -t` could never find the messages.
  No live deployments exist, so no operator filters break; the CHANGELOG
  and README still tell operators to update searches for the old tag.
  Folded into the unreleased version on `development`.
- **Revisit if:** Never expected; a further rename would break filters.

## D4: Refuse unsafe configuration files, like the other three tools (2026-12-07)

- **Decision:** A configuration file not owned by root, writable by group or
  others, or whose owner and mode can't be read is refused (error, exit 1,
  never sourced). 1.1.0 had only warned (VI-4).
- **Alternatives:** Keep warning.
- **Why:** Decided by the human on 2026-12-07, for consistency with
  ozo-znap-and-zhip, ozo-rdiff-backup and ozo-mariadb-backup: the file is run
  as code by root. Folded into the unreleased 1.1.0, which is already a
  minor bump.
- **Revisit if:** An operator needs a non-root-owned configuration (for
  example a managed file share); that would be an opt-in, not a default.
- **Note (2026-12-07):** The unreleased 1.1.0 named above ships as 2.0.0
  (D8).

## D5: UEFI guests through an optional `VM_BOOT` setting (2026-12-07)

- **Decision:** Full guest installs are fixed on both sides: ozo-kickstart-library's guest kickstarts use `reqpart` (BIOS and UEFI), and ozo-virt-install gets an optional `VM_BOOT`. Decided by the human on 2026-12-07. Linny chose the name and values: `VM_BOOT="uefi"` passes `--boot uefi,menu=on`; unset passes `--boot menu=on` exactly as before (virt-install's default firmware, BIOS with virt-install 5.1). Any other value is refused. There's no `bios` value: on AlmaLinux 10 (libvirt 12.5.0) `--boot firmware=bios` fails with "Unable to find 'bios' firmware that is compatible with the current configuration", because only the edk2 firmware has a description in `/usr/share/qemu/firmware/` (seabios-bin ships none). **Verified** live 2026-12-07 on `ozo-lab-alma10`.
- **Alternatives:** Kickstart fix only; a free-form `VM_BOOT` passed through to `--boot`; a `bios` value that sets nothing.
- **Why:** The name follows `VM_CPU`/`VM_OSINFO` (named after the virt-install option). A closed value list keeps `--boot` sub-options out of the configuration, like the other strict checks (VI-5). A `bios` value that silently did nothing would mislead if virt-install's default changes.
- **Revisit if:** An operator needs Secure Boot settings or a specific loader; add values (for example `uefi-secureboot`) rather than a pass-through.

## D6: qcow2 file disks besides block devices (2026-12-07)

- **Decision:** `VM_DISK` may name a qcow2 file. Decided by the human on 2026-12-07, as part of the unreleased 1.1.0 (already a minor bump). Design (Linny):
  - A `VM_DISK` that is a block device behaves exactly as before, including every in-use refusal. A path ending in `.qcow2` that isn't a block device is a file disk; anything else gets the old "does not exist" error.
  - **Create if missing**, with the new `VM_DISK_SIZE` (whole GiB) through virt-install (`path=...,size=N,format=qcow2`, sparse). An existing file is used as it is; `VM_DISK_SIZE` is then ignored with a warning. `VM_DISK_SIZE` with a block device is refused.
  - The resolved path must be under `/var/lib/libvirt/images` (resolved too), whose directory must exist, and contain only `A-Za-z0-9._/@+-`.
  - An existing file is refused if another guest uses it, a process has it open (`/proc/*/fd`), a loop device is attached (`losetup -j`), `qemu-img info` fails (this also catches a running QEMU's lock), it isn't qcow2, or it has a backing file or external data file. A file still to be created is refused if another guest's definition names it.
  - After a failed install the script removes the file only if this run found it missing (virt-install itself also removes storage it created: "Removing disk ..."). An existing file is never removed.
  - The RPM now requires `qemu-img`.
- **Alternatives:** Require an existing file (the operator runs `qemu-img create`); create only, refusing any existing file; any directory with a libvirt storage pool.
- **Why:** Create-if-missing is the one-step path operators expect, and reusing a prepared file mirrors how block devices are reused. Requiring qcow2 with no backing or data file stops a reused raw disk (whose guest could have written a qcow2 header pointing at a host file) from exposing another file. The image directory has the right SELinux label on EL, so files there work without relabelling.
- **Revisit if:** Operators keep images elsewhere (a separate pool or mount); add an opt-in setting for the directory rather than dropping the check.
- **Note (2026-12-07):** The unreleased 1.1.0 named above ships as 2.0.0 (D8).

## D7: Ship `/usr/sbin/ozo-virt-install` as a link (2026-12-07)

- **Decision:** The RPM ships `/usr/sbin/ozo-virt-install`, a relative symbolic link to `ozo-virt-install.sh`, which keeps working. Decided by the human on 2026-12-07.
- **Alternatives:** Rename the script (breaks existing callers); keep only the `.sh` name.
- **Why:** The README showed the command without `.sh`; the link gives that name without breaking anyone.
- **Revisit if:** Never expected; removing either name would break callers.

## D8: Release as 2.0.0 (2026-12-07)

- **Decision:** The next release is **2.0.0**, replacing the unreleased
  1.1.0 everywhere (README, CHANGELOG, SECURITY.md, spec, `ozo-rpmbuild.sh`,
  script header). 1.1.0 never shipped, so it gets no entry of its own; 1.0.1
  stays as the last released version. Decided by the human on 2026-12-07,
  for all four OZO Systems Automation tools. This is a deliberate
  major-version signal, which the global versioning rule allows, not a
  breaking change: existing configurations still work.
- **Alternatives:** 1.1.0, as the minor rule gives for backwards-compatible
  new settings (D2, D6).
- **Why:** In the human's words, to err on the side of caution about possible
  live deployments given the volume of changes, and because it's "fitting,
  since they can also be considered the first 'Andy + Claude' versions". The
  CHANGELOG entry and the README's upgrade note each say in one sentence that
  2.0.0 marks a large reworking and that existing configurations keep
  working, so operators aren't alarmed.
- **Revisit if:** Never expected for this release; later releases go back to
  the patch and minor rules.

## D9: The kickstart decides the installed guest's network; keep "Upgrading to 2.0.0" (2026-12-07)

- **Decision (the human, 2026-12-07):** it is fine for the kickstart's
  contents to override the configuration file: the installed guest's
  network and host name come from the kickstart (the library's guests use
  DHCP and `almalinux`), and `VM_IP`/`VM_HOSTNAME` apply to the
  installation only. The README states this. Commela's README section
  "Upgrading to 2.0.0" stays.
- **Alternatives:** carry the static address into the installed guest.
- **Why:** the human's call.
- **Revisit if:** operators need a static address in the installed guest
  (a kickstart of their own can set it).

## D10: %defattr 0755 and lint the built RPM; release as 2.0.1 (2026-12-07)

- **Decision (the human, 2026-12-07):** add `%defattr(-,root,root,0755)` as
  the first line of `%files` (the team standard in
  `claude/knowledge/linux-pitfalls.md`), lint the built RPM as well as the
  spec in `ozo-rpmbuild.sh`, and release as 2.0.1.
- **Alternatives:** remove the build hosts' default ACL (rejected: the
  human keeps it so the `rpmbuild` group shares the tree); leave it as a
  later hardening (rejected once the published RPM was shown to have 0775
  directories).
- **Why:** a package's modes shouldn't depend on the host that built it,
  and linting only the spec can't see directory modes.
- **Revisit if:** the package ever needs a group-writable directory (give
  it an explicit `%attr`).

