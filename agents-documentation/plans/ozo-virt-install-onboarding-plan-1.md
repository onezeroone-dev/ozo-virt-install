# ozo-virt-install: onboarding plan (variant 1)

Author: Linny (Senior Server Engineer), 2026-12-04. Status: selected.

## Context

`ozo-virt-install.sh` is the One Zero One tool for standing up KVM guests: it
wraps `virt-install`, points the guest's installer at a kickstart (normally
one from `ozo-kickstart-library`, served under
`https://repositories.onezeroone.dev/ks/`), and sets autostart. It is packaged
as an RPM by this repo's spec and `ozo-rpmbuild.sh`, built and signed in
`ozo-rpmbuild`, and installed through `onezeroone-release`.

## (a) Read and understand

Reading is done (KNOWLEDGE.md). Still to do:

1. Ask the human which kickstart the example should reference and whether EL9 builds are published.
2. Ask on which KVM host(s) it is used (OS, release), and whether the guests'
   disks are always LVM logical volumes.

## (b) Initial code review (Linny)

In a throwaway `almalinux:10` container (and `almalinux:9`):

- `shellcheck -s bash ozo-virt-install.sh ozo-rpmbuild.sh`.
- `rpmlint ozo-virt-install.spec` and the built RPM.
- Behaviour: idempotence (running twice must not harm the first guest), error
  reporting, root checks, sourcing the config.
- Packaging policy and FHS: real `Requires:`, SPDX `License: GPL-2.0-only` or
  `-or-later` (to be confirmed with the human and Lawra), `%license LICENSE`,
  `%doc README.md`, macros for paths, whether the example config belongs in
  `%doc` instead of the live config directory.

Findings so far:

**Must fix**
- Failure cleanup (lines 155-157) runs `virsh destroy` and `virsh undefine` on
  `${VM_HOSTNAME}` whatever the cause. On a name clash that is the existing
  guest. Refuse early if `virsh dominfo "${VM_HOSTNAME}"` succeeds, and only
  clean up a domain this run created.
- No automated test suite (CRITICAL under the global testing standard). See (d).

**Should fix**
- Line 67 calls the undefined `ozo-err` (should be `ozo-log`).
- Line 109 logs `${1}` inside a function; use `${CONFIGURATION}`.
- Line 176 discards all output, hiding `virt-install` errors, `virsh list` and the console hint. Log `virt-install`'s stderr instead.
- Quote every expansion; `command -v` instead of `which`; consider `set -euo pipefail` with care for the intended non-fatal checks.
- Spec `Requires:` should list `virt-install`, `libvirt-client`, `systemd`, `util-linux`.
- Example config uses plain-HTTP `OS_LOCATION` and a kickstart name that doesn't exist in the library.

**Consider**
- Parse the config as `KEY=value` instead of sourcing it.
- Support file-backed (qcow2) disks.
- Ship a symlink or document the `.sh` command name consistently.
- `ozo-rpmbuild.sh` issues shared with the other package repos (see `ozo-rpmbuild`'s plan).

## (c) Comments and documentation pass with Commela

Commela checks the README against the script (command name, log location
`journalctl -t "OZO Virt-Install"`, which kickstarts to use, the Debian
"PENDING" sections), the CHANGELOG, and the script's comments, then adds the
credits section from `agents-documentation/README.md`.

## (d) Tests

There is no automated test suite: **CRITICAL** per the global testing standard.
Proposed suite, all on a development machine, no KVM needed:

1. **shellcheck** on both scripts.
2. **Bats unit tests** with stub `virt-install`, `virsh`, `systemctl`, `logger` and `id` placed first on `PATH`, recording their arguments to a file:
   - missing or unreadable config, missing required variables, non-block `VM_DISK`, not root: each fails with the right log message;
   - optional `VM_MAC` adds `,mac=` to `--network`;
   - success path calls `virsh autostart`;
   - **regression test**: a pre-existing guest name must not lead to `virsh destroy` or `undefine` (fails on today's code);
   - the missing-disk message is logged (fails today because of `ozo-err`).
3. **Packaging:** `rpmlint`; build, install, upgrade (with an edited config in `conf.d`) and remove in throwaway `almalinux:9` and `almalinux:10` containers.
4. **Live test (separate, opt-in):** create a guest on a disposable KVM host or
   nested VM with a test kickstart. Not run by default.

Document the command (for example `bats tests/` and `tests/package.sh`) in the
README and KNOWLEDGE.md.

## Teammates

- **PaulBlart:** worth a short look at running as root with a sourced config
  and at installing over plain HTTP, alongside the kickstart-library review.
- **Commela:** M3.
- **Contesta:** once (d) exists.
