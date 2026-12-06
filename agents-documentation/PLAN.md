# Plan

## Goal

`ozo-virt-install` creates KVM guests safely and repeatably: it never harms an
existing guest, reports clearly what it did, installs from the RPM with the
right dependencies on EL9 and EL10, is documented, and is covered by an
automated test suite that runs without a real KVM host.

## Milestones

Legend: `[x]` done · `[~]` in progress · `[ ]` pending · `[-]` dropped

- [x] **M1: Understand the project**: what the script does, its config, packaging and how it uses the kickstart library. Reading done 2026-12-04 (see KNOWLEDGE.md). Plan: [plans/ozo-virt-install-onboarding-plan-1.md](plans/ozo-virt-install-onboarding-plan-1.md)
- [x] **M2: Initial code review**: done 2026-12-06 by Linny, [REVIEW-2026-12-06-CODE.md](REVIEW-2026-12-06-CODE.md), with PaulBlart's [REVIEW-2026-12-06-SECURITY.md](REVIEW-2026-12-06-SECURITY.md). Must and should fixes, and PaulBlart's this-cycle items, fixed in 1.1.0 (D2); VI-4 partly (warning, not refusal).
- [ ] **M3: Comments and documentation pass with Commela**: README accuracy (command name, examples, Debian "PENDING"), comments in the script.
- [~] **M4: Automated test suite**: written 2026-12-06 by Linny: 54 Bats unit tests (stubs, shellcheck), live KVM tests and an EL9/EL10 package test (both opt-in). All pass. Remaining: Contesta's audit and official run.

## Plan variants

| Plan file | Status | Notes |
|---|---|---|
| `plans/ozo-virt-install-onboarding-plan-1.md` | Selected | Only variant; written 2026-12-04 by Linny. |
