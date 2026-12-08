# Agent documentation: ozo-virt-install

OZO Virt-Install (`ozo-virt-install.sh`) is a Bash wrapper around `virt-install`
that defines and starts a KVM guest from a small configuration file, boots it
into an unattended kickstart install (typically from `ozo-kickstart-library`),
and sets it to autostart. It ships as the `ozo-virt-install` RPM from the One
Zero One repository.

These files carry project state between sessions. They're written for an
agent, but they're readable by the operator. They're maintained by the
`handoff` skill.

## Reading order for a new session

1. [STATUS.md](STATUS.md): where things stand and what to do next. Start here.
2. [PLAN.md](PLAN.md): goals and milestones, done and pending.
3. [KNOWLEDGE.md](KNOWLEDGE.md): facts, commands, pitfalls and expertise.
4. [DECISIONS.md](DECISIONS.md): why things are the way they are.
5. [SOURCES.md](SOURCES.md): research references.
6. [LOG.md](LOG.md): session history, if you need more context.

Approved plans are kept in [plans/](plans/), named
`<project>-<subject>-plan-<variant>.md`. The current one is
[plans/ozo-virt-install-onboarding-plan-1.md](plans/ozo-virt-install-onboarding-plan-1.md).

## Other project docs

- [../README.md](../README.md): prerequisites, installation, configuration and usage.
- [../CHANGELOG.md](../CHANGELOG.md): version history (1.0.0, 1.0.1).
- [../ozo-virt-install.sh](../ozo-virt-install.sh): the script.
- [../ozo-virt-install-guest-example.conf](../ozo-virt-install-guest-example.conf): example guest configuration.
- [../ozo-virt-install.spec](../ozo-virt-install.spec) and [../ozo-rpmbuild.sh](../ozo-rpmbuild.sh): RPM packaging and build.

Related repos: `ozo-kickstart-library` (kickstarts the guests install from),
`ozo-onezeroone-release` (repository users install from), `ozo-rpmbuild` (build tree).

## Contributors

Agents who have worked on this project, with their role. Each handoff adds
anyone new. Commela builds the credits in the repo's root README from this
list, so keep it accurate and don't remove past contributors.

- Claude (consultant): onboarding setup and coordination
- Linny: Senior Server Engineer; onboarding plan, code review, test suites and the 2.0.0 fixes; 2.0.1 packaging fix
- PaulBlart: security review (2026-12-06)
- Lawra: licensing review (2026-12-06)
- Commela: comments, README, SECURITY.md and credits (2026-12-06); documentation pass (2026-12-07)
- Contesta: test audit (2026-12-06); official runs (2026-12-07)
