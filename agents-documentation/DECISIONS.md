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
