# Security policy

## Supported versions
Only the latest release of OZO Virt-Install gets security fixes. Versions before 2.0.0 have known security problems that 2.0.0 fixes; see the [change log](CHANGELOG.md).

## Reporting a vulnerability
Please report security problems privately, not in a public issue:

- **Preferred:** use GitHub's private vulnerability reporting: on this repository's **Security** tab, select **Report a vulnerability**.
- **Or by email:** alievertz@onezeroone.dev.

Say which release you used, what you found and how to reproduce it. This is a one-person project maintained in spare time: reports are read and answered as soon as possible, but there's no guaranteed response time, and fixes come with no warranty (see [License](README.md#license)).

## Setting it up safely
The script runs as `root` and runs the guest configuration file you give it as code. Keep configuration files owned by `root` and not writable by group or others, don't let other users run the script through `sudo`, and fetch installation sources and kickstart files over `https://`. See [Configuration](README.md#configuration).
