# Knowledge

Labels: **Verified** (observed or tested, with evidence) · **Inferred**
(reasoned, not tested) · **Hypothesis** (to be tested)

## Environment and commands

- **No automated tests exist.** There is no test command yet; PLAN.md M4 proposes one. **Verified** (2026-12-04): no test files.
- Run: `sudo /usr/sbin/ozo-virt-install.sh /etc/ozo-virt-install.conf.d/<guest>.conf` on a KVM host with `libvirt`, `libvirt-client` and `virt-install` installed and `libvirtd` running. Output goes to syslog with tag `OZO Virt-Install`, facility `local0` (read it with `journalctl -t "OZO Virt-Install"`). **Verified**: README and script.
- Build: on the build host, `bash ozo-rpmbuild.sh` from the repo root (tars the script and example config into `/srv/rpmbuild/SOURCES`, then rpmlint, rpmbuild, sign). **Verified**: script text (not run).
- The Windows workstation and its WSL Debian 13 instance have no `shellcheck`, `bats`, `rpmlint`, `docker` or `podman`. **Verified** (2026-12-04).

## Architecture and key facts

- The script is Bash (`#!/bin/bash`), version 1.0.1, licensed GPL-2.0 (LICENSE file). **Verified**.
- Flow: `ozo-virt-install-validate-configuration` sources the config file (so the config is executed as root), checks the 13 required variables, that `VM_DISK` is a block device, that `virsh`, `virt-install` and `systemctl` exist, and starts `libvirtd` if needed; then `virt-install` runs with `--location`, a kickstart via `inst.ks=`, a static IP via the `ip=` boot argument, serial console and `--noautoconsole`; then `virsh autostart`. **Verified**: script lines 31-166.
- Only block-device disks are supported (`[[ ! -b "${VM_DISK}" ]]`). **Verified**: line 65.
- The RPM installs `/usr/sbin/ozo-virt-install.sh` (0700) and `/etc/ozo-virt-install.conf.d/ozo-virt-install-guest-example.conf` (0644). `Requires: bash` only. **Verified**: spec.
- The example config points `OS_KICKSTART` at `https://repositories.onezeroone.dev/ks/almalinux-10.0-minimal.cfg` and `OS_LOCATION` at plain-HTTP `http://repo.almalinux.org/almalinux/10/BaseOS/x86_64/os/`. **Verified**: example config. That kickstart name isn't in `ozo-kickstart-library`. **Verified**: file list of that repo.

## Pitfalls and fixes

- **Destroys an existing guest on name clash.** If `virt-install` fails for any reason, the else branch runs `virsh destroy ${VM_HOSTNAME}` and `virsh undefine ${VM_HOSTNAME}` (lines 155-157). When the failure is "name already in use", that stops and undefines the existing guest. **Inferred** from the script and `virt-install` behaviour; to be proved by a Bats test with stubs. Fix: check `virsh dominfo` before installing and refuse if the name exists; only clean up a domain this run created.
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

- `virt-install` with an existing name exits non-zero before touching the guest, so the cleanup then harms it. **Hypothesis**: Bats with a stub `virt-install` that exits 1 and a stub `virsh` that records calls; assert `destroy` isn't called on a pre-existing name.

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
