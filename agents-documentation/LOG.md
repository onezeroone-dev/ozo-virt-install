# Session log

Newest first. Use 3–6 lines per session.

## 2026-12-05 (OZO Linux Lab ready)

Agents: the consultant.

- Orchestrator-level side quest, no work on this repo itself: the human declared the OZO Linux Lab ready, and Linny has root on both lab VMs by key. STATUS.md's note on the lab was updated to match (it had said "forthcoming").

## 2026-12-04

- Agents: consultant, Linny
- Onboarding: Linny read the script, config, spec and build script, and created `agents-documentation/` and the onboarding plan.
- Found: failure cleanup can destroy an existing guest of the same name; undefined `ozo-err`; empty `${1}` in a log message; all output discarded; thin `Requires:`. No automated tests (critical).
- No code changed. Next: M2 code review and a Bats test that proves the cleanup bug.
