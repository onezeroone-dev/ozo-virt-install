# OZO Virt-Install Installation, Configuration, and Usage
## Overview
This script assists with virtual server deployment using `virt-install` to define and start a guest (domain) on a Linux KVM host. It requires the path to a file containing guest configuration information. Results are written to the system log (typically `/var/log/messages` or `/var/log/syslog`).

## Prerequisites
Install the required Linux KVM packages and start the required services.

### AlmaLinux 10, Red Hat Enterprise Linux 10, Rocky Linux 10
```bash
dnf -y install libvirt libvirt-client virt-install
systemctl enable --now libvirtd
```
### Debian
PENDING.

## Installation
To install this script on your Linux KVM system, you must first register the One Zero One repository.

### AlmaLinux 10, Red Hat Enterprise Linux 10, Rocky Linux 10 (RPM)
```bash
rpm -Uvh https://repositories.onezeroone.dev/el/10/noarch/onezeroone-release-latest.el10.noarch.rpm
rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-ONEZEROONE
dnf repolist
dnf -y install ozo-virt-install
```

### AlmaLinux 9, Red Hat Enterprise Linux 9, Rocky Linux 9 (RPM)
```bash
rpm -Uvh https://repositories.onezeroone.dev/el/9/noarch/onezeroone-release-latest.el9.noarch.rpm
rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-ONEZEROONE
dnf repolist
dnf -y install ozo-virt-install
```

### Debian (DEB)
PENDING.

## Configuration
Using `/etc/ozo-virt-install.conf.d/ozo-virt-install-guest-example.conf` as a template, create a configuration file that represents your desired VM. The configuration file is run as root, so keep it owned by root and not writable by group or others; the script warns if it isn't. Don't grant this script to other users through `sudo`.

Use `https://` for `OS_LOCATION` and `OS_KICKSTART`; the script warns about plain `http://`, because anyone on the network path could change what the guest installs. `KVM_NETWORK` is a libvirt network name (see `virsh net-list`), such as `default`.

The script refuses to run if a guest named `VM_HOSTNAME` already exists, or if `VM_DISK` is mounted, used as swap, part of an LVM volume group or RAID array, or used by another guest.

Optional settings:

| Setting | Passed to `virt-install` as | Use |
|---|---|---|
| `VM_MAC` | `--network ...,mac=` | A fixed MAC address for the guest. |
| `VM_OSINFO` | `--osinfo` | The guest OS name (`virt-install --osinfo list`), for example `almalinux10`. Needed when `virt-install` can't detect the OS from `OS_LOCATION`; it then stops with "OS name is required". |
| `VM_CPU` | `--cpu` | The guest CPU model. Under nested KVM (for example KVM inside Hyper-V) guests may hang early in boot unless you set `host-passthrough,disable=tsc-deadline`. |

## Usage
```
ozo-virt-install
    <String>
```

## Examples
```bash
ozo-virt-install.sh /etc/ozo-virt-install.conf.d/ozo-virt-install-guest-example.conf
```

Progress and errors are shown on the terminal and written to the system log with the tag `OZO Virt-Install` (`journalctl -t "OZO Virt-Install"`). The exit code is 0 on success and 1 on any failure.

## Testing
The unit tests use stub versions of `virt-install`, `virsh` and the other system commands, so they need no KVM host or root. They need [Bats](https://github.com/bats-core/bats-core) with the `bats-support` and `bats-assert` libraries, and ShellCheck:
```bash
bats tests/unit/
```
The integration tests run only when asked. As root on a disposable KVM host with internet access, `tests/integration/live-kvm.bats` creates a real guest (named `ozotest-vi-*`, on a loop device it creates) and removes it afterwards; `tests/integration/package-test.sh` builds, installs, upgrades and removes the RPM in AlmaLinux 9 and 10 containers with podman:
```bash
OZO_VI_INTEGRATION=1 bats tests/integration/live-kvm.bats
OZO_VI_INTEGRATION=1 bash tests/integration/package-test.sh [/path/to/previous-release]
```

## Notes
Please visit [One Zero One](https://onezeroone.dev) to learn more about my other work.
