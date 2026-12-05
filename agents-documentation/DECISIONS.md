# Decisions

Append-only. Newest at the bottom. To change a decision, add a new entry that
supersedes the old one, and note that in the old entry.

## D1: Work on branch development for onboarding (2026-12-04)

- **Decision:** Onboarding work (agent documentation, then review and fixes) happens on the `development` branch. Agents don't commit or push; the consultant commits after review.
- **Alternatives:** Working directly on `main`; a separate onboarding branch per agent.
- **Why:** Decided by the human on 2026-12-04. Keeps `main` as the published state while the project is reviewed, and fits the human's habit of squash-merging feature branches.
- **Revisit if:** The human changes branching practice for these repos.
