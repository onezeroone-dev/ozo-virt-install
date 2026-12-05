# Plan

## Goal

`ozo-virt-install` creates KVM guests safely and repeatably: it never harms an
existing guest, reports clearly what it did, installs from the RPM with the
right dependencies on EL9 and EL10, is documented, and is covered by an
automated test suite that runs without a real KVM host.

## Milestones

Legend: `[x]` done · `[~]` in progress · `[ ]` pending · `[-]` dropped

- [~] **M1: Understand the project**: what the script does, its config, packaging and how it uses the kickstart library. Reading done 2026-12-04 (see KNOWLEDGE.md). Plan: [plans/ozo-virt-install-onboarding-plan-1.md](plans/ozo-virt-install-onboarding-plan-1.md)
- [ ] **M2: Initial code review**: shellcheck, rpmlint, packaging policy and behaviour review; findings grouped must fix / should fix / consider.
- [ ] **M3: Comments and documentation pass with Commela**: README accuracy (command name, examples, Debian "PENDING"), comments in the script.
- [ ] **M4: Automated test suite (missing; CRITICAL)**: Bats with stubbed libvirt tools, shellcheck, rpmlint, and install/upgrade/remove in throwaway EL9/EL10 containers.

## Plan variants

| Plan file | Status | Notes |
|---|---|---|
| `plans/ozo-virt-install-onboarding-plan-1.md` | Selected | Only variant; written 2026-12-04 by Linny. |
