# Status: resume here

Last handoff: 2026-12-05

The project is being onboarded. Linny read every file on 2026-12-04 and wrote
the onboarding plan; nothing in the project was changed. Reading found one
serious bug: if `virt-install` fails because a guest with the same name already
exists, the cleanup branch runs `virsh destroy` and `virsh undefine` on that
**existing** guest (see KNOWLEDGE.md). There are also smaller bugs (an undefined
`ozo-err` call, an empty `${1}` in a log message, all output sent to
`/dev/null`) and no automated test suite (critical under the global testing standard).

## Blocker

None.

## Next steps

1. Follow [plans/ozo-virt-install-onboarding-plan-1.md](plans/ozo-virt-install-onboarding-plan-1.md),
   starting at M2 (initial code review): `shellcheck -s bash ozo-virt-install.sh ozo-rpmbuild.sh`,
   `rpmlint ozo-virt-install.spec`. None of these tools are on the Windows
   workstation or in its WSL Debian instance (checked 2026-12-04); ask the human
   before installing them, or use a throwaway `almalinux:10` container.
2. Confirm the destroy-existing-guest bug with a Bats test using stubbed
   `virt-install` and `virsh` (plan section d) before anyone fixes it, so the
   fix comes with a failing-then-passing test.
3. Then M3 (Commela) and M4 (the rest of the test suite).

## Done but unverified

- Nothing changed. The bugs in KNOWLEDGE.md come from reading the script, not running it.

## Open questions

- Is an EL9 build published? The README gives EL9 install steps, but
  `ozo-rpmbuild` has only an el10 SRPM for this package.
- Which kickstart should the example config point at? It names
  `https://repositories.onezeroone.dev/ks/almalinux-10.0-minimal.cfg`, which is
  not a file in `ozo-kickstart-library` (closest: `ozo-almalinux-10-guest-ks.cfg`).
- Should the tool support file-backed disks (qcow2), or only block devices as now?
- **OZO Linux Lab (ready 2026-12-05):** two disposable Hyper-V VMs, `OZO Linux Lab AlmaLinux` (AlmaLinux 10, 172.16.1.3) and `OZO Linux Lab Debian` (Debian 13, 172.16.1.4), where Linny has root over SSH (`ssh ozo-lab-alma10`, `ssh ozo-lab-debian13`) to build, lint and test Linux work. Use the WSL distros for quick lint, and the lab when the work needs a real machine. Linny's access to the RPM build hosts is still pending. Details: `~/Git/Orchestrator/claude/labs/ozo-linux-lab.md`.
