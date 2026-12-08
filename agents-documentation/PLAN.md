# Plan

## Goal

`ozo-virt-install` creates KVM guests safely and repeatably: it never harms an
existing guest, reports clearly what it did, installs from the RPM with the
right dependencies on EL9 and EL10, is documented, and is covered by an
automated test suite that runs without a real KVM host.

## Milestones

Legend: `[x]` done · `[~]` in progress · `[ ]` pending · `[-]` dropped

- [x] **M1: Understand the project**: what the script does, its config, packaging and how it uses the kickstart library. Reading done 2026-12-04 (see KNOWLEDGE.md). Plan: [plans/ozo-virt-install-onboarding-plan-1.md](plans/ozo-virt-install-onboarding-plan-1.md)
- [x] **M2: Initial code review**: done 2026-12-06 by Linny, [REVIEW-2026-12-06-CODE.md](REVIEW-2026-12-06-CODE.md), with PaulBlart's [REVIEW-2026-12-06-SECURITY.md](REVIEW-2026-12-06-SECURITY.md). Must and should fixes, and PaulBlart's this-cycle items, fixed in 2.0.0 (then numbered 1.1.0; D2, D8); VI-4 partly (warning, not refusal).
- [x] **M3: Comments and documentation pass with Commela** (done 2026-12-06: README, SECURITY.md, house-style comments, Acknowledgements; Lawra's licence review [REVIEW-2026-12-06-LICENCE.md](REVIEW-2026-12-06-LICENCE.md)): README accuracy (command name, examples, Debian "PENDING"), comments in the script.
- [x] **M4: Automated test suite** (done 2026-12-06: Contesta's final run, Green and sound, [REVIEW-2026-12-06-TESTS.md](REVIEW-2026-12-06-TESTS.md)): written 2026-12-06 by Linny: 54 Bats unit tests (stubs, shellcheck), live KVM tests and an EL9/EL10 package test (both opt-in). All pass. Remaining: Contesta's audit and official run.
- [x] **M5: First development cycle** (done 2026-12-06 on `development` as 1.1.0, renumbered 2.0.0 by D8, under D2: the destroy-existing-guest fix, PaulBlart's this-cycle items, modular libvirt sockets, `VM_CPU` and `VM_OSINFO`; not yet released)
- [x] **M6: The human's 2026-12-07 decisions** (done 2026-12-07: log tag D3, refuse unsafe configs D4, VM_BOOT uefi D5, qcow2 disks D6, link D7, renumbered 2.0.0 D8; Contesta Green)
- [x] **M7: Release 2.0.0** (done 2026-12-07: [v2.0.0](https://github.com/onezeroone-dev/ozo-virt-install/releases/tag/v2.0.0); RPMs built and published by the human)
- [x] **M8: Release 2.0.1** (done 2026-12-07: [v2.0.1](https://github.com/onezeroone-dev/ozo-virt-install/releases/tag/v2.0.1); doc-directory modes, D10; Contesta Green 2026-12-07; `merge-release`, then the human builds and publishes)

## Plan variants

| Plan file | Status | Notes |
|---|---|---|
| `plans/ozo-virt-install-onboarding-plan-1.md` | Selected | Only variant; written 2026-12-04 by Linny. |
