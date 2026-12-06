# OZO Virt-Install Change Log

|Date|Version|Comment|
|----|-------|-------|
|2026-Dec-06|1.1.0|Refuses a guest name that already exists (a failed run no longer destroys and undefines an existing guest of the same name) and cleans up only a guest it created; refuses a VM disk that is mounted, swap, held by LVM/RAID/dm-crypt or used by another guest; validates configuration values; warns about plain-HTTP sources and about configuration files not owned by root or writable by others; shows its output and logs virt-install errors instead of discarding them; no longer starts libvirtd on hosts that use the modular libvirt daemons; new optional settings VM_CPU (virt-install --cpu) and VM_OSINFO (virt-install --osinfo); the example uses HTTPS, the libvirt "default" network and the ozo-almalinux-10-guest-ks.cfg kickstart; RPM declares its dependencies, owns its configuration directory, keeps an edited example on upgrade, and is licensed GPL-2.0-only; automated tests.|
|2025-Aug-02|1.0.1|Corrected message label in ozo-log function.|
|2023-Mar-19|1.0.0|Initial release.|
