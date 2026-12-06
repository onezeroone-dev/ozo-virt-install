# Security review: ozo-virt-install (2026-12-06)

Reviewer: PaulBlart. Branch `development`, script version 1.0.1. Reading-only
review; no lab machines used. Line numbers refer to `ozo-virt-install.sh`
unless another file is named.

## Scope and method

- Read in full: `ozo-virt-install.sh`, `ozo-virt-install-guest-example.conf`,
  `ozo-virt-install.spec`, `ozo-rpmbuild.sh`, `agents-documentation/KNOWLEDGE.md`;
  the onboarding plan's PaulBlart line. Sampled the two guest kickstarts in
  `ozo-kickstart-library` because the example config points guests at that
  library.
- Ran: `shellcheck` 0.10.0 (WSL Debian), `-S warning`: exit 1 (SC2120,
  SC1090, SC2043; nothing security-relevant).
- Ran: `git log --all -p` grep for secrets: nothing. gitleaks not installed.
- Ran: `gh api .../private-vulnerability-reporting`: `false`; no `SECURITY.md`.
- Not checked: whether `almalinux-10.0-minimal.cfg` exists on
  repositories.onezeroone.dev (I didn't fetch it); Anaconda's package
  signature checking during install (from memory, below).

## Threat model

Interactive tool, run by root on a KVM host with a config path on the command
line. No cron, no network listener, no secrets. The realistic risks are
operator mistakes with destructive power, and the integrity of what the new
guest boots and installs.

## Findings

### VI-1 High: any install failure stops and undefines an existing guest of the same name

- **Where:** lines 152–157.
- **Weakness:** CWE-672 / CWE-754 (acting on a resource this run doesn't own).
- **Failure:** if `VM_HOSTNAME` names an existing guest (a copied config, a
  typo, a re-run), `virt-install` fails with "name already in use", and the
  cleanup runs `virsh destroy` (hard power-off) and `virsh undefine` on the
  **production** guest. Data on its disk survives, but in-flight writes don't,
  and its definition (and UEFI NVRAM) is gone. No attacker needed; one
  mistyped config takes a server down.
- **Status:** **Inferred** (KNOWLEDGE agrees).
- **Fix (this cycle, Linny):** refuse to start if `virsh dominfo
  "${VM_HOSTNAME}"` succeeds; clean up only a domain this run created (record
  that `virt-install` got as far as defining it). **Compatible:** yes; the
  only change is refusing a run that would have destroyed a guest.
- **Test:** stub `virsh dominfo` to succeed and `virt-install` to fail; assert
  `destroy`/`undefine` are never called. Fails today.

### VI-2 Medium: `VM_DISK` can be any block device, including one in use

- **Where:** lines 62–69 (only checks `-b`), 133 (`--disk path=${VM_DISK}`).
- **Weakness:** CWE-20.
- **Failure:** the installer's kickstart typically clears the disk. Point
  `VM_DISK` at the host's root LV, a mounted filesystem, swap, an LVM PV, or
  another guest's disk, and the install wipes it.
- **Fix (this cycle, Linny):** refuse if the device is mounted or swap
  (`findmnt`, `swapon --show`), has holders (`/sys/class/block/*/holders`,
  `lsblk`), is a PV, or appears in any domain's `virsh domblklist`.
  **Compatible:** yes; refuses only dangerous runs.

### VI-3 Medium: the example installs from plain HTTP

- **Where:** `ozo-virt-install-guest-example.conf:2`:
  `OS_LOCATION="http://repo.almalinux.org/..."`.
- **Weakness:** CWE-319 / CWE-494 (download without integrity check).
- **Attack:** anyone on the network path (the host's LAN, its upstream, a
  hostile Wi-Fi in a lab) can substitute the installer kernel and initrd that
  `virt-install --location` fetches, giving them the new guest from its first
  boot. I believe Anaconda doesn't enforce package GPG checks during
  installation by default (from memory, unverified), so packages fetched over
  HTTP are exposed the same way.
- **Fix (this cycle, Linny; README with Commela):** change the example to
  `https://` (the kickstart library already uses HTTPS for the same mirror);
  have the script log a warning when `OS_LOCATION` or `OS_KICKSTART` isn't
  HTTPS. **Compatible:** yes; existing configs are untouched (the example isn't
  `%config`, but operators copy it rather than edit it in place), and a warning
  isn't a refusal.

### VI-4 Low: config sourced as root from any path

- **Where:** lines 48–51, path from `$1` (line 172).
- **Weakness:** CWE-94 if the file is writable by someone other than root.
- **Today:** root runs it with root's own file, so it's same-trust. It turns
  into a root escalation if anyone ever delegates it with `sudo` and lets the
  caller pick the config.
- **Fix (this cycle, Linny; README with Commela):** refuse a config not owned
  by root or writable by group or others; README note: don't grant this
  script through `sudo`. **Compatible:** yes for correctly owned configs.

### VI-5 Low: config values build the kernel command line unvalidated

- **Where:** line 133 (`--extra-args "inst.ks=${OS_KICKSTART} ... ip=${VM_IP}::..."`),
  `--name ${VM_HOSTNAME}`, `MAC_OPTION`.
- **Weakness:** CWE-88.
- **Failure:** a value with a space adds installer arguments (for example a
  second `inst.ks=`, `inst.sshd`, `inst.vnc` without a password); a stray
  comma in `VM_MAC` adds `--network` sub-options. Same-trust today.
- **Fix (this cycle, Linny):** validate IPs, netmask, hostname, MAC, memory
  and CPUs against strict patterns; quote and use an argument array.
  **Compatible:** yes for valid configs.

### VI-6 Low: errors are discarded

Line 176 sends everything to `/dev/null` (KNOWLEDGE). For an interactive tool
the operator can't see why an install failed or that VI-1's cleanup ran.
Send output to the terminal and the journal. Compatible.

## Shared with the other three repos

### C-1 Medium: predictable build directory lets a local user trojan a signed RPM

`ozo-rpmbuild.sh:8`, `:18`, `:32` (`tar`), `:58` (`rpm --addsign`).
CWE-377/379. `mktemp -d`, `set -euo pipefail`, `git archive`. Build-only;
compatible. Linny.

### C-2 Medium (process): no `SECURITY.md`, private reporting off

**Verified** off via `gh api`. Commela writes it; the human enables reporting.

### C-3 Low: spec hygiene

`/etc/ozo-virt-install.conf.d` is unowned; add `%dir %attr(0750,root,root)`.
Script 0700 is right. `License: GPL`: Lawra.

### No test suite (critical under the global testing standard)

Each fix needs a Bats test with stubbed `virsh`, `virt-install`, `systemctl`
and `logger`, failing on the current code and passing on the fix.

## Outside this repo (for its own agents-documentation)

- **ozo-kickstart-library, Medium, first-boot takeover window:** the guest
  kickstarts create a wheel account `user` / `password` with sshd enabled and
  SSH open in the firewall, then expire the password. Expiry forces a change
  at first login, but **whoever logs in first sets it**, including an
  attacker on the guest's network between install and the operator's first
  login. With `ozo-virt-install` the guest gets a static, predictable IP.
  Direction: ship an SSH public key (`sshkey`) instead, or lock the account
  and set a password from a local-only source; or at least disable password
  SSH until first console login. This is a deliberate published design
  ("on purpose"), so it's the human's call; record it in that repo.
- **Example config points at a kickstart the library doesn't contain:**
  `OS_KICKSTART=.../almalinux-10.0-minimal.cfg`, while the library has
  `ozo-almalinux-10-guest-ks.cfg`. Either a stale URL (the install fails) or
  a file served outside version control (unreviewed). Linny to check which.

## Fix in this cycle vs. design change

| ID | Severity | This cycle (compatible) | Design change for the human |
|----|----------|-------------------------|-----------------------------|
| VI-1 | High | Refuse existing name; clean up only own domain | — |
| VI-2 | Medium | Refuse in-use disks | — |
| VI-3 | Medium | HTTPS example; warn on HTTP | — |
| VI-4 | Low | Owner/mode check; README "no sudo" | `KEY=value` parser |
| VI-5 | Low | Validate values; argument array | — |
| VI-6 | Low | Output to terminal and journal | — |
| C-1 | Medium | `mktemp -d` in `ozo-rpmbuild.sh` | — |
| C-2 | Medium | `SECURITY.md`; human enables reporting | — |
| kickstart | Medium | — | Key-based first login (ozo-kickstart-library) |
