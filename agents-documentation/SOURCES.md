# Sources

| Source | Accessed | What it established | Status |
|---|---|---|---|
| `README.md`, `CHANGELOG.md`, `ozo-virt-install.sh`, `ozo-virt-install-guest-example.conf`, `ozo-virt-install.spec`, `ozo-rpmbuild.sh`, `LICENSE` | 2026-12-04 | Behaviour, configuration, packaging, licence (GPL-2.0) | Current |
| `ozo-rpmbuild/SPECS/ozo-virt-install.spec`, `ozo-rpmbuild/SRPMS/` | 2026-12-04 | Spec drift; only el10 SRPMs exist | Current |
| `ozo-kickstart-library/` file list | 2026-12-04 | The example config's kickstart name isn't in the library | Current |
| [virt-install(1)](https://github.com/virt-manager/virt-manager/blob/main/man/virt-install.rst) | 2026-12-04 (reference for M2) | `--location`, `--extra-args`, `--disk`, name-clash behaviour | Current |
| `curl` GET of `https://repositories.onezeroone.dev/ks/almalinux-10.0-minimal.cfg` (404) and `.../ozo-almalinux-10-guest-ks.cfg` (200, identical to the library) | 2026-12-06 | Example kickstart URL was dead; the replacement is served | Current |
| OZO Linux Lab AlmaLinux 10: `/usr/lib/systemd/system/{libvirtd,virtqemud}.service`, `systemctl list-unit-files` | 2026-12-06 | Modular daemons by default; `virtqemud.service` `Conflicts=libvirtd.service` | Current |
| Live run of virt-install 5.1.0 on AlmaLinux 10 (osinfo-db 20260812) | 2026-12-06 | "OS name is required" for the AlmaLinux 10 BaseOS tree without `--osinfo` | Current |
| rpmlint 2.8.0 (EPEL 10) and EL9's rpmlint, in `almalinux:9`/`almalinux:10` containers | 2026-12-06 | Built-RPM findings; EL10 flagged the old FSF address in LICENSE (gone after Lawra's current GPLv2 text, rebuilt 2026-12-06) | Current |
| [Anaconda boot options](https://anaconda-installer.readthedocs.io/en/latest/boot-options.html) | 2026-12-04 (reference for M2) | `inst.ks=`, `ip=` syntax | Current |
