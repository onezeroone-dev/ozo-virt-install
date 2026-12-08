# OZO Virt-Install Installation, Configuration, and Usage
## Overview
OZO Virt-Install creates a virtual machine (a libvirt _guest_, or _domain_) on a Linux KVM host from a configuration file. It checks the configuration, then runs `virt-install` to define and start the guest, installs the operating system from a network location with a kickstart file (an answer file for the installer), and sets the guest to start with the host.

It's written for system administrators who build Enterprise Linux guests on an Enterprise Linux KVM host.

## Prerequisites
A KVM host running AlmaLinux, Red Hat Enterprise Linux or Rocky Linux 9 or 10, with QEMU, libvirt and `virt-install`:

```bash
dnf -y install qemu-kvm libvirt libvirt-client virt-install
systemctl start virtqemud.socket virtnetworkd.socket virtstoraged.socket virtnodedevd.socket virtsecretd.socket virtinterfaced.socket virtnwfilterd.socket virtproxyd.socket virtlogd.socket virtlockd.socket
virsh version
```

The `libvirt` package doesn't install QEMU itself, so install `qemu-kvm` too, or `virsh version` fails with "could not find capabilities".

These systems use libvirt's modular daemons (such as `virtqemud` for QEMU guests and `virtnetworkd` for networks), each started by its socket when it's first needed. Installing the packages enables these sockets for the next boot but doesn't start them. Until you start them (as above) or restart the host, `virsh version` fails with "failed to connect to the hypervisor".

If `virsh version` fails when the script starts, the script tries to start `virtqemud.socket` itself, and also `virtnetworkd.socket` and `virtstoraged.socket` when they're installed; it doesn't start the other sockets. Don't start `libvirtd` on these hosts: it conflicts with `virtqemud` and stops it.

Each guest also needs:

* a disk that nothing else is using: a block device such as an LVM logical volume, or a qcow2 file in `/var/lib/libvirt/images` (the script can create the file);
* a libvirt network for it to join (see `virsh net-list`), such as `default`;
* an installation source and a kickstart file the installer can reach, preferably over `https://`.

## Installation
To install this script on your KVM host, first register the One Zero One repository.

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

### Debian
There's no Debian package yet.

### Upgrading to 2.0.0
Version 2.0.0 marks a large reworking rather than a break: existing configuration files keep working. Before you upgrade, read the [change log](CHANGELOG.md), which lists what may need attention: configuration files must be owned by `root` and not writable by group or others, plain-HTTP sources should change to `https://`, and monitoring that searches for the old system log tag needs updating.

## Configuration
Using `/etc/ozo-virt-install.conf.d/ozo-virt-install-guest-example.conf` as a template, create a configuration file for each guest you want to build, for example `/etc/ozo-virt-install.conf.d/web01.conf`. The script runs the file as code, as `root`, so it must be owned by `root` and not writable by group or others; the script refuses a file that isn't (fix it with `chown root:` and `chmod go-w`).

Required settings:

|Setting|Example value|Description|
|-------|-------------|-----------|
|OS_LOCATION|`https://repo.almalinux.org/almalinux/10/BaseOS/x86_64/os/`|The network installation source, passed to `virt-install --location`.|
|OS_KICKSTART|`https://repositories.onezeroone.dev/ks/ozo-almalinux-10-guest-ks.cfg`|The kickstart file the installer follows.|
|KVM_NETWORK|`default`|The libvirt network name (see `virsh net-list`), not the bridge name.|
|KVM_NETDEV_MODEL|`virtio`|The guest's network card model.|
|VM_HOSTNAME|`almalinux-10-minimal`|The guest's name in libvirt and its host name during installation.|
|VM_MEMORY|`2048`|Memory in MiB.|
|VM_CPUS|`2`|Number of virtual CPUs.|
|VM_DISK|`/dev/server-vg/guest-lv`|The guest's disk: a block device, or a qcow2 file whose name ends in `.qcow2` (see [Disks](#disks)).|
|VM_IP|`10.0.0.10`|The guest's IPv4 address during installation.|
|VM_GATEWAY|`10.0.0.1`|The guest's default gateway during installation.|
|VM_NETMASK|`255.255.255.0`|The guest's netmask, or a prefix length such as `24`.|
|VM_NAMESERVER|`1.1.1.1`|The DNS server the guest uses during installation.|
|VM_NETDEV|`enp1s0`|The name of the guest's network interface.|

Optional settings:

|Setting|Passed to `virt-install` as|Use|
|-------|---------------------------|---|
|VM_MAC|`--network ...,mac=`|A fixed MAC address for the guest.|
|VM_OSINFO|`--osinfo`|The guest OS name (`virt-install --osinfo list`), for example `almalinux10`. Needed when `virt-install` can't detect the OS from `OS_LOCATION`; it then stops with "OS name is required". On AlmaLinux 10 with `virt-install` 5.1, detection failed for the example's `OS_LOCATION`, so set `VM_OSINFO="almalinux10"` for AlmaLinux 10 guests.|
|VM_CPU|`--cpu`|The guest CPU model. Leave it unset for the default. Under nested KVM (KVM inside another hypervisor, for example Hyper-V), guests may hang early in boot unless you set `host-passthrough,disable=tsc-deadline`.|
|VM_BOOT|`--boot uefi`|Set it to `uefi` for UEFI firmware. Leave it unset for the default firmware that `virt-install` chooses, as earlier versions did (BIOS with `virt-install` 5.1). There's no `bios` value, because libvirt on Enterprise Linux 10 can't select BIOS firmware by name; leave `VM_BOOT` unset for BIOS. The kickstart must suit the firmware: one with a fixed `/boot/efi` partition installs only with `uefi`, and one with a fixed `biosboot` partition only with BIOS. The One Zero One guest kickstarts use `reqpart` and install on either.|
|VM_DISK_SIZE|`--disk ...,size=`|The size in GiB of a qcow2 `VM_DISK` file that doesn't exist yet, for example `24`; the script creates the file at that size. It applies only to qcow2 files; with a block device, the script refuses it.|

### Disks
`VM_DISK` is either a block device or a qcow2 file:

* **Block device** (any path that is a block device, as in earlier versions), for example an LVM logical volume. The script refuses one that is mounted, used as swap, part of an LVM volume group or RAID array, held by another device, or used by another guest.
* **qcow2 file**: a path ending in `.qcow2` that isn't a block device. It must be in `/var/lib/libvirt/images` or a directory below it (whose SELinux label lets QEMU use it on Enterprise Linux), and the directory must exist. The path may contain only letters, digits and `. _ / @ + -`.
  * If the file doesn't exist, the script creates it as a sparse qcow2 file of `VM_DISK_SIZE` GiB. If the installation then fails, the script removes the file it created.
  * If the file exists, the script uses it as it is (`VM_DISK_SIZE` is ignored, with a warning), but refuses it if it isn't a qcow2 image, has a backing file or an external data file, is open in another process (such as a running guest), is attached to a loop device, or is a disk of another guest. It never removes a file that existed before the run.

  The script inspects existing qcow2 files with `qemu-img`, from the `qemu-img` package, which the RPM installs.

Use `https://` for `OS_LOCATION` and `OS_KICKSTART`; the script warns about plain `http://`, because anyone on the network path could change what the guest installs.

The network settings (`VM_IP` and the others) apply while the guest installs. The kickstart file decides the installed system's own network settings and host name.

Before it runs `virt-install`, the script refuses to continue if a guest named `VM_HOSTNAME` already exists, or if `VM_DISK` is in use (see [Disks](#disks)). If `virt-install` fails, the script removes the guest it was creating, and never a guest that existed before.

## Usage
```bash
/usr/sbin/ozo-virt-install CONFIGURATION_FILE
```

Run the script as `root`, with the path to one guest's configuration file. `/usr/sbin/ozo-virt-install` is a link to `/usr/sbin/ozo-virt-install.sh`, the name earlier versions installed, which still works. Because the script runs that file as `root`, don't let other users run it through `sudo`: anyone allowed to would be able to run any code as `root` by giving it a file of their own.

## Examples
### Example 1: Build a guest from a configuration file
```bash
/usr/sbin/ozo-virt-install /etc/ozo-virt-install.conf.d/web01.conf
```

This checks `web01.conf`, creates the guest, starts the installation and sets the guest to start with the host. When it finishes, it lists all guests and shows the command for connecting to the new guest's console, `virsh console <VM_HOSTNAME>`.

### Example 2: Build a UEFI guest on a new qcow2 file
In the guest's configuration file, replace the block-device `VM_DISK` with these settings:

```bash
VM_DISK="/var/lib/libvirt/images/web02.qcow2"
VM_DISK_SIZE=24
VM_BOOT="uefi"
```

The script creates `web02.qcow2` as a 24 GiB sparse file and builds a guest with UEFI firmware. The `ozo-almalinux-10-guest-ks.cfg` kickstart needs a disk of about 21.5 GiB.

## Outputs
Progress and errors are shown on the terminal and written to the system log with facility `local0` and the tag `ozo-virt-install`. Find them with `journalctl -t`:

```bash
journalctl -t ozo-virt-install --since today
```

Version 1.0.x used the tag `OZO Virt-Install`, which `journalctl -t` can't find because of the space; if your monitoring searches for it, change it to `ozo-virt-install`.

The exit status is 0 on success and 1 on any failure.

## Testing
The unit tests use stub versions of `virt-install`, `virsh` and the other system commands (stand-in scripts that record how they were called), and a stand-in for the script's block-device check, so they need no KVM host, no block device and no `root`, and run in a plain container. They need [Bats](https://github.com/bats-core/bats-core) with the `bats-support` and `bats-assert` libraries, and ShellCheck:

```bash
bats tests/unit/
```

To run the unit tests against another copy of the script, for example an earlier release, set `OZO_VI_UNDER_TEST` to its path. Copies from before 2.0.0 have no replaceable block-device check, so also set `OZO_VI_TEST_BLOCKDEV` to a real block device node such as `/dev/sda` (the stand-ins for `lsblk` and `virsh` mean the device itself isn't touched):

```bash
OZO_VI_UNDER_TEST=/path/to/old/ozo-virt-install.sh OZO_VI_TEST_BLOCKDEV=/dev/sda bats tests/unit/
```

The integration tests run only when asked (set `OZO_VI_INTEGRATION=1`; once it's set, a missing prerequisite such as not being `root` is a failure, not a skip). As `root` on a disposable KVM host with internet access, `tests/integration/live-kvm.bats` creates a real guest (named `ozotest-vi-*`, on a loop device it creates) and removes it afterwards; `tests/integration/package-test.sh` builds, installs, upgrades and removes the RPM in AlmaLinux 9 and 10 containers with podman. It builds the RPM in a tree with a group-writable default ACL (access control list), as the build hosts have, and checks that the documentation and licence directories still come out mode 0755; it installs `setfacl` (the `acl` package) in the containers itself:

```bash
OZO_VI_INTEGRATION=1 bats tests/integration/live-kvm.bats
OZO_VI_INTEGRATION=1 bash tests/integration/package-test.sh [/path/to/previous-release]
```

The live test takes optional settings, described at the top of `tests/integration/live-kvm.bats`: `OZO_VI_BOOT=uefi` for a UEFI guest, `OZO_VI_DISK=qcow2` for a qcow2 disk file instead of a loop device, `OZO_VI_KICKSTART` for another kickstart URL, and `OZO_VI_FULL_INSTALL=1` to wait for the whole installation and then boot the installed guest. For example, a full UEFI install on a qcow2 file:

```bash
OZO_VI_INTEGRATION=1 OZO_VI_FULL_INSTALL=1 OZO_VI_BOOT=uefi OZO_VI_DISK=qcow2 bats tests/integration/live-kvm.bats
```

To build an unsigned test RPM in a scratch tree on an Enterprise Linux machine, without touching `/srv/rpmbuild` or needing the signing key, set two variables that the build hosts leave unset:

```bash
OZO_RPMBUILD_TOPDIR=/var/tmp/rpmbuild-test OZO_RPMBUILD_NOSIGN=1 bash ozo-rpmbuild.sh
```

## Notes
* [Change log](CHANGELOG.md)
* [Security policy](SECURITY.md): how to report a security problem.
* Please visit [One Zero One](https://onezeroone.dev) to learn more about my other work.

## License
Copyright (C) 2023-2026 Andy Lievertz.

This script is free software, released under the [GNU General Public License, version 2](LICENSE) only (SPDX: `GPL-2.0-only`). It comes with no warranty, to the extent permitted by law; see sections 11 and 12 of the licence.

## Trademarks
Red Hat and Red Hat Enterprise Linux are trademarks or registered trademarks of Red Hat, Inc. or its subsidiaries in the United States and other countries. AlmaLinux is a trademark of the AlmaLinux OS Foundation. Rocky Linux is a trademark of the Rocky Enterprise Software Foundation. Debian is a registered trademark owned by Software in the Public Interest, Inc. Linux® is the registered trademark of Linus Torvalds in the U.S. and other countries. Hyper-V is a trademark of the Microsoft group of companies. Claude and Claude Code are trademarks of Anthropic. This project isn't affiliated with, sponsored by or endorsed by any of these organisations; their names are used only to identify the software that the script works with or was built with.

## Acknowledgements
This project was developed with Claude (Anthropic) through Claude Code, working as a consultant alongside the agents Linny (Linux and KVM code review, fixes and tests), PaulBlart (security review), Lawra (licensing review), Commela (comments and documentation) and Contesta (test audit). The consultant and the agents are all Claude, run with different instructions. The maintainer, Andy Lievertz, directed and reviewed all of this work and remains responsible for it.
