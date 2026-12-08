Name:      ozo-virt-install
Version:   2.0.1
Release:   1%{?dist}
Summary:   Assists with virtual server deployment using virt-install
BuildArch: noarch

License:   GPL-2.0-only
URL:       https://github.com/onezeroone-dev/ozo-virt-install
Source0:   %{name}-%{version}.tar.gz

Requires:  bash
Requires:  coreutils
# virsh (libvirt-client); a file dependency, which rpmlint accepts
Requires:  /usr/bin/virsh
Requires:  systemd
Requires:  util-linux
Requires:  virt-install
# qemu-img inspects existing qcow2 disk files
Requires:  qemu-img
Recommends: libvirt-daemon-kvm

%description
This script assists with virtual server deployment using virt-install to
define and start a guest (domain) on a Linux KVM host.

%prep
%setup -q

%build
# Nothing to build: the package is a shell script and an example configuration.

%install
install -D -p -m 0644 ozo-virt-install-guest-example.conf %{buildroot}%{_sysconfdir}/ozo-virt-install.conf.d/ozo-virt-install-guest-example.conf
install -D -p -m 0700 ozo-virt-install.sh %{buildroot}%{_sbindir}/ozo-virt-install.sh
# The command without .sh, as a relative symbolic link; the .sh name keeps working
ln -s ozo-virt-install.sh %{buildroot}%{_sbindir}/ozo-virt-install

%files
# Set default attributes so the doc and licence directories are 0755; a default ACL on the build tree would otherwise make them 0775
%defattr(-,root,root,0755)
%license LICENSE
%doc README.md CHANGELOG.md
%dir %attr(0750,root,root) %{_sysconfdir}/ozo-virt-install.conf.d
%config(noreplace) %attr(0644,root,root) %{_sysconfdir}/ozo-virt-install.conf.d/ozo-virt-install-guest-example.conf
%attr(0700,root,root) %{_sbindir}/ozo-virt-install.sh
%{_sbindir}/ozo-virt-install

%changelog
* Mon Dec 07 2026 One Zero One RPM Manager <repositories@onezeroone.dev> - 2.0.1-1
- Package: set the documentation and licence directories to mode 0755, even
  when the build tree has a default ACL (rpmlint non-standard-dir-perm).
* Mon Dec 07 2026 One Zero One RPM Manager <repositories@onezeroone.dev> - 2.0.0-1
- Security: refuse a guest name that already exists; clean up only a guest
  this run created (1.0.x could destroy an existing guest of the same name)
- Security: the example installs over HTTPS; change http:// to https:// in
  OS_LOCATION and OS_KICKSTART of existing configurations yourself
- Refuse a VM disk that is mounted, swap, held by LVM or RAID, or used by another guest
- Validate configuration values; warn about plain-HTTP sources
- Security: refuse configuration files not owned by root or writable by others
- System log tag is now ozo-virt-install (journalctl -t finds it)
- Show output and log virt-install errors instead of discarding them
- Don't start libvirtd on hosts that use the modular libvirt daemons; start
  the virtqemud, virtnetworkd and virtstoraged sockets there instead
- New optional settings VM_CPU (virt-install --cpu) and VM_OSINFO
  (virt-install --osinfo)
- New optional setting VM_BOOT="uefi" gives the guest UEFI firmware
- VM_DISK may name a qcow2 file under /var/lib/libvirt/images, created with
  the new VM_DISK_SIZE (GiB) if missing; files in use are refused
- New command name /usr/sbin/ozo-virt-install, a symbolic link to
  ozo-virt-install.sh, which keeps working
- Example uses the libvirt default network and the
  ozo-almalinux-10-guest-ks.cfg kickstart
- Declare dependencies, license GPL-2.0-only, own the configuration directory
* Sat Aug 02 2025 One Zero One RPM Manager <repositories@onezeroone.dev> - 1.0.1-1
- Corrected message label in ozo-log function
* Sun Mar 19 2023 One Zero One RPM Manager <repositories@onezeroone.dev> - 1.0.0-1
- Initial release
