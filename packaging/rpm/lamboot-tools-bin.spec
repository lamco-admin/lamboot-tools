Name:           lamboot-tools
Version:        0.10.1
Release:        1%{?dist}
Summary:        The Linux UEFI boot toolkit: diagnose, repair, migrate
License:        MIT OR Apache-2.0
URL:            https://lamco.ai/products/lamboot-tools/
# Prebuilt-repackage model (apt.lamco.ai / OBS prebuilt parity; see
# ../PACKAGING.md). Source0 is the published release tarball, which carries the
# shell suite and the vendored static-musl component binaries under
# vendor/bin/<arch>/. The binaries are installed as shipped and kept out of the
# strip scripts below, so the bytes match vendor/BINARY-PROVENANCE.txt. The
# build-from-source spec for Copr is the sibling lamboot-tools.spec: its
# %%build, %%install, %%files and scriptlets are the same text as this one's
# (tests/packaging-rpm.bats requires it), so both give the same packages. This
# one leaves out only the %%check suite.
#
# The checksum of Source0 is verified by the publish pipeline, not committed.
Source0:        https://github.com/lamco-admin/%{name}/releases/download/v%{version}/%{name}-%{version}.tar.gz

# The prebuilt vendored static-musl binaries (lamboot-tools-firmware
# subpackage) carry no usable debuginfo; disable the debuginfo subpackage so
# rpmbuild does not try to extract build-ids from them and fail.
%global debug_package %{nil}

# Do NOT let rpmbuild's BRP scripts re-strip the vendored binaries. They are
# already stripped, and re-stripping rewrites the bytes (breaking the
# BuildID/sha256 recorded in vendor/BINARY-PROVENANCE.txt and any detached
# verification of the audited upstream binary). debug_package %%{nil} only drops
# the debuginfo SUBPACKAGE; the strip BRPs still run unless neutralised here.
%global __strip /bin/true
%global __brp_strip %{nil}
%global __brp_strip_static_archive %{nil}
%global __brp_strip_comment_note %{nil}

# Arch model: the lamboot-tools-firmware subpackage ships prebuilt x86_64 /
# aarch64 binaries, so it is arch-specific. RPM does not allow an arch-specific
# subpackage under a BuildArch: noarch main package, so the main package is
# arch-tagged even though its own payload is pure shell. The pure-shell
# lamboot-migrate and lamboot-toolkit-pve subpackages stay BuildArch: noarch.

# Build-time only (for man page generation + tests, not installed)
BuildRequires:  make
BuildRequires:  bash
BuildRequires:  sed
BuildRequires:  coreutils
BuildRequires:  findutils
BuildRequires:  gzip
BuildRequires:  /usr/bin/awk
BuildRequires:  systemd-rpm-macros

# Runtime deps — base toolkit function. packaging/dependencies.tsv is the one
# table every channel's dependencies come from; tests/packaging-deps.bats checks
# this block against it.
Requires:       bash >= 4.3
Requires:       python3
Requires:       util-linux
Requires:       coreutils
Requires:       findutils
# The file, not a package: whichever awk the system has serves.
Requires:       /usr/bin/awk
Requires:       sed
Requires:       efibootmgr
Requires:       dosfstools
%{?systemd_requires}

# Tools that call these fail with an install hint when they're absent.
Recommends:     gdisk
Recommends:     parted
Recommends:     jq
Recommends:     rsync
Recommends:     file
Recommends:     openssl
Recommends:     binutils
Recommends:     virt-firmware
Recommends:     mokutil
Recommends:     sbsigntools
Recommends:     bubblewrap
Recommends:     lamboot-migrate = %{version}-%{release}

# Bundled Rust component binaries (capability auditor + GRUB reader). Weak
# dependency: dnf installs it by default on supported arches, but the suite
# functions without it (lamboot-doctor / lamboot-migrate degrade gracefully).
Recommends:     lamboot-tools-firmware = %{version}-%{release}

# The LamBoot range the tools were tested against: 0.16.0 to 0.17.1.
Suggests:       lamboot >= 0.16.0
Suggests:       qemu-img
Suggests:       tpm2-tools
Suggests:       systemd-ukify
Suggests:       cryptsetup
Suggests:       dracut

%description
lamboot-tools is a comprehensive CLI suite for diagnosing, repairing,
migrating, and maintaining UEFI boot configurations on Linux systems.

Core tools:

  lamboot-diagnose      Generic UEFI boot-chain scanner (flagship)
  lamboot-esp           ESP health, inventory, stale-file cleanup
  lamboot-backup        UEFI boot config snapshot/restore/show/list
  lamboot-repair        Online + offline boot repair
  lamboot-migrate       Automated BIOS→UEFI + cross-bootloader migration
  lamboot-doctor        Guided diagnose→repair→verify wrapper
  lamboot-uki-build     Unified Kernel Image builder
  lamboot-signing-keys  Secure Boot key lifecycle management
  lamboot-toolkit       Suite dispatcher
  lamboot-inspect       LamBoot-specific deep introspection (Python)

Every tool emits structured JSON conforming to a stable schema v1. Every
finding at warning severity or above includes a machine-readable
remediation command and documentation URL.

Works on any Linux UEFI system regardless of installed bootloader.
Treats GRUB, systemd-boot, rEFInd, Limine, and LamBoot as first-class
peers.

Built by the authors of LamBoot.

# ─────────────────────────────────────────────────────────────────────────
# Subpackage: lamboot-migrate — standalone BIOS→UEFI migration tool
# (Dual-published per R22; also available as independent RPM via
#  packaging/rpm/lamboot-migrate-standalone.spec for users who want
#  just the migration tool with no toolkit dependency.)
# ─────────────────────────────────────────────────────────────────────────
%package -n lamboot-migrate
Summary:        Automated Linux BIOS to UEFI migration tool
License:        MIT OR Apache-2.0
BuildArch:      noarch
Requires:       bash >= 4.3
Requires:       gdisk
Requires:       dosfstools
Requires:       efibootmgr
Requires:       util-linux
Requires:       rsync
Requires:       /usr/bin/awk

%description -n lamboot-migrate
lamboot-migrate is the first automated Linux BIOS→UEFI migration tool.
Converts MBR → GPT, creates an ESP, installs a UEFI-capable bootloader,
rewrites fstab, creates NVRAM boot entries, and verifies the result.
Seven preflight safety guardrails refuse unsafe migrations (hybrid MBR,
Windows dual-boot, LVM/dm-crypt root, etc.).

This subpackage exists for users who want just the migration tool. It carries
the single-file (inlined) form, which needs no other lamboot-tools file, so it
installs alone or beside lamboot-tools. The complete lamboot-tools package
provides additional diagnostic and repair utilities.

# ─────────────────────────────────────────────────────────────────────────
# Subpackage: lamboot-toolkit-pve — Proxmox VE host-side companion
# Installed only on Proxmox hosts. Source lives in the same dev repo
# (pve/ subtree); built from the same source tarball as core.
# Versions in lockstep with core (per §8.3).
# ─────────────────────────────────────────────────────────────────────────
%package -n lamboot-toolkit-pve
Summary:        Proxmox VE host-side companion to lamboot-tools
License:        MIT OR Apache-2.0
BuildArch:      noarch
Requires:       lamboot-tools = %{version}-%{release}
Requires:       bash >= 4.3
Requires:       coreutils
Requires:       util-linux
Requires:       python3 >= 3.9
Requires:       perl
Requires:       systemd
# The command is update-alternatives everywhere; the package that brings it
# is named after it on openSUSE and `alternatives` on Fedora and RHEL.
%if 0%{?suse_version}
Requires(post): update-alternatives
Requires(preun): update-alternatives
%else
Requires(post): alternatives
Requires(preun): alternatives
%endif
Conflicts:      lamboot < 0.17.0
Recommends:     jq
Recommends:     virt-firmware
Recommends:     bubblewrap

%description -n lamboot-toolkit-pve
lamboot-toolkit-pve is the Proxmox VE host-side companion to
lamboot-tools. Five tools for fleet-wide LamBoot integration on
Proxmox hosts:

  lamboot-pve-setup        Per-VM LamBoot integration setup
                           (fw_cfg args + hookscript + per-VM JSON)
  lamboot-pve-fleet        Fleet-wide inventory / setup / status / report
  lamboot-pve-monitor      Host-side NVRAM health reader for LamBoot VMs
  lamboot-pve-ovmf-vars    OVMF variables builder with cert pre-enrollment
  lamboot-pve-migrate      BIOS to UEFI migration of a VM, host side

Also installed: the VM hookscript (in /usr/share/lamboot-toolkit-pve), the
monitor's service and timer (installed, not enabled), and a tmpfiles.d snippet
that makes /var/log/lamboot and /var/lib/lamboot.

Reads /etc/lamboot/fleet.toml (shared config with LamBoot's
hookscript).

Requires lamboot-tools (this package version) on the same host for the
shared library. Requires lamboot-hookscript.pl >= 0.8.5 for the fw_cfg
file-reference-pattern hookscript; lamboot-pve-setup will emit a
remediation hint if an older hookscript is detected.

Intended for Proxmox VE host installation only. Not useful outside a
Proxmox environment.

# ─────────────────────────────────────────────────────────────────────────
# Subpackage: lamboot-tools-firmware — bundled Rust component binaries
# Arch-specific: ships prebuilt static-musl x86_64 / aarch64 binaries built
# from the sibling repos lamco-admin/lamboot-{capcheck,reader} and vendored
# under vendor/bin/<arch>/. Pulled in via Recommends from the core package;
# the suite degrades gracefully without it. Built only on supported arches.
# ─────────────────────────────────────────────────────────────────────────
%ifarch x86_64 aarch64
%package -n lamboot-tools-firmware
Summary:        Bundled firmware-audit and GRUB-reader binaries for lamboot-tools
License:        MIT OR Apache-2.0
Requires:       lamboot-tools = %{version}-%{release}

%description -n lamboot-tools-firmware
Prebuilt, statically linked (musl) binaries of the lamboot-tools Rust
components:

  lamboot-capcheck   Vendor-neutral firmware and platform capability auditor
                     (consumed by lamboot-doctor and lamboot-migrate)
  lamboot-reader     GRUB configuration reader and resolver (standalone CLI)

The binaries are built from the sibling source repositories
(github.com/lamco-admin/lamboot-capcheck and lamboot-reader) and vendored into
the lamboot-tools release. Statically linked so a single binary per arch runs
across distributions with no runtime dependency. THIRD_PARTY_NOTICES for the
bundled crate dependencies are installed under the package license directory.
%endif

%prep
%autosetup

%build
# Build the inlined forms (self-contained single-file tools: the lamboot-migrate
# subpackage ships its inlined form) and the sourced forms.
make build PREFIX=%{_prefix} LIBDIR=%{_prefix}/lib/lamboot-tools

# Regenerate man pages from help registries (single-source-of-truth). The date
# is SOURCE_DATE_EPOCH, which rpmbuild sets from the newest changelog entry.
make man

%install
# Sourced form (depends on the shared library from this package).
# INSTALL_FIRMWARE=0: the vendored binaries are installed explicitly below,
# per arch, so packaging stays deterministic (the Makefile firmware install
# keys off the build host's uname, which we do not want to rely on here).
# INSPECT_MODE=alternatives: lamboot-inspect is registered through
# update-alternatives (see lamboot-inspect-alternative), not owned as a file.
# ENABLE_UNITS=0: the %%post scriptlet enables the unit, not the install.
%make_install PREFIX=%{_prefix} \
              BINDIR=%{_bindir} \
              LIBDIR=%{_prefix}/lib/lamboot-tools \
              MANDIR=%{_mandir} \
              DOCDIR=%{_docdir}/%{name} \
              UNITDIR=%{_unitdir} \
              INSPECT_MODE=alternatives \
              ENABLE_UNITS=0 \
              INSTALL_FIRMWARE=0

# The Proxmox companion: PVE_WITH_LIB=0 because the library comes from this
# package, which the subpackage requires.
make install-pve DESTDIR=%{buildroot} \
              PREFIX=%{_prefix} \
              BINDIR=%{_bindir} \
              LIBDIR=%{_prefix}/lib/lamboot-tools \
              MANDIR=%{_mandir} \
              UNITDIR=%{_unitdir} \
              TMPFILESDIR=%{_tmpfilesdir} \
              SYSCONFDIR=%{_sysconfdir} \
              PVE_DATADIR=%{_datadir}/lamboot-toolkit-pve \
              PVE_DOCDIR=%{_docdir}/lamboot-toolkit-pve \
              PVE_WITH_LIB=0

# The migrate subpackage ships the inlined, self-contained tool.
install -m 0755 build/inlined/lamboot-migrate %{buildroot}%{_bindir}/lamboot-migrate

# Enable the post-boot verdict service on install: a package preset, which
# `systemctl preset` (run by the scriptlet) honors. The unit's conditions make
# it a silent no-op on a host with no LamBoot trust log.
install -d %{buildroot}%{_presetdir}
echo 'enable lamboot-inspect.service' > %{buildroot}%{_presetdir}/90-lamboot-tools.preset

# The Makefile install target places LICENSE-*, README.md, CHANGELOG.md into
# DOCDIR so that non-RPM consumers (make install PREFIX=/usr/local) get them.
# Under rpmbuild we use %%license and %%doc directives below to place them at
# /usr/share/licenses/<pkg> and /usr/share/doc/<pkg> correctly — so remove
# the Makefile-placed copies to avoid "installed but unpackaged" errors.
rm -f %{buildroot}%{_docdir}/%{name}/LICENSE-MIT
rm -f %{buildroot}%{_docdir}/%{name}/LICENSE-APACHE
rm -f %{buildroot}%{_docdir}/%{name}/README.md
rm -f %{buildroot}%{_docdir}/%{name}/CHANGELOG.md
# The vendor notices and the provenance record are the firmware subpackage's.
rm -f %{buildroot}%{_docdir}/%{name}/*THIRD_PARTY_NOTICES.md
rm -f %{buildroot}%{_docdir}/%{name}/BINARY-PROVENANCE.txt

# Bundled firmware binaries, installed explicitly per arch. The reader and
# capcheck man pages were already installed by the Makefile's man loop; on
# unsupported arches we remove them so they are not orphaned (no firmware
# subpackage is produced there).
%ifarch x86_64 aarch64
install -m 0755 vendor/bin/%{_arch}/lamboot-capcheck %{buildroot}%{_bindir}/lamboot-capcheck
install -m 0755 vendor/bin/%{_arch}/lamboot-reader   %{buildroot}%{_bindir}/lamboot-reader
%endif
%ifnarch x86_64 aarch64
rm -f %{buildroot}%{_mandir}/man1/lamboot-capcheck.1* \
      %{buildroot}%{_mandir}/man1/lamboot-reader.1*
%endif

%files
%license LICENSE-MIT LICENSE-APACHE
%doc README.md CHANGELOG.md

# Core tools (lamboot-migrate is its own subpackage; lamboot-inspect and its man
# page are alternatives, so no file of this package is /usr/bin/lamboot-inspect).
%{_bindir}/lamboot-diagnose
%{_bindir}/lamboot-esp
%{_bindir}/lamboot-backup
%{_bindir}/lamboot-repair
%{_bindir}/lamboot-doctor
%{_bindir}/lamboot-toolkit
%{_bindir}/lamboot-uki-build
%{_bindir}/lamboot-signing-keys
%{_bindir}/lamboot-nvram

# Everything under the library directory is this package's: the shared shell
# library (every file the packaging/lib-files.txt ship rule names), the Python
# tools lamboot-inspect and lamboot-nvram with their packages, the alternatives
# helper and the inspect man page it registers. A new library file needs no
# line here.
%{_prefix}/lib/lamboot-tools

# The post-boot verdict service, enabled by the preset below.
%{_unitdir}/lamboot-inspect.service
%{_presetdir}/90-lamboot-tools.preset

# Sample units; never enabled by an install.
%{_docdir}/%{name}/examples

# The kernel-update hook scripts lamboot-uki-build install-hook copies into the
# system; a person asks for them, no package script installs them.
%{_datadir}/lamboot-tools

# Man pages
%{_mandir}/man1/lamboot-diagnose.1*
%{_mandir}/man1/lamboot-esp.1*
%{_mandir}/man1/lamboot-backup.1*
%{_mandir}/man1/lamboot-repair.1*
%{_mandir}/man1/lamboot-doctor.1*
%{_mandir}/man1/lamboot-toolkit.1*
%{_mandir}/man1/lamboot-uki-build.1*
%{_mandir}/man1/lamboot-signing-keys.1*
%{_mandir}/man1/lamboot-nvram.1*
%{_mandir}/man5/lamboot-tools-schema.5*
%{_mandir}/man7/lamboot-tools.7*

%files -n lamboot-migrate
%license LICENSE-MIT LICENSE-APACHE
%doc README.md
%{_bindir}/lamboot-migrate
%{_mandir}/man1/lamboot-migrate.1*

%files -n lamboot-toolkit-pve
%license LICENSE-MIT LICENSE-APACHE
%doc pve/README.md
%{_bindir}/lamboot-pve-setup
%{_bindir}/lamboot-pve-fleet
%{_bindir}/lamboot-pve-monitor
%{_bindir}/lamboot-pve-ovmf-vars
%{_bindir}/lamboot-pve-migrate
%{_mandir}/man1/lamboot-pve-*.1*
%{_unitdir}/lamboot-monitor.service
%{_unitdir}/lamboot-monitor.timer
%{_unitdir}/lamboot-pve-monitor.service
%{_tmpfilesdir}/lamboot-toolkit-pve.conf
%config(noreplace) %{_sysconfdir}/logrotate.d/lamboot-toolkit-pve
%{_datadir}/lamboot-toolkit-pve
%{_docdir}/lamboot-toolkit-pve

%ifarch x86_64 aarch64
%files -n lamboot-tools-firmware
%license LICENSE-MIT LICENSE-APACHE
%license vendor/notices/lamboot-capcheck.THIRD_PARTY_NOTICES.md
%license vendor/notices/lamboot-reader.THIRD_PARTY_NOTICES.md
%doc vendor/BINARY-PROVENANCE.txt
%{_bindir}/lamboot-capcheck
%{_bindir}/lamboot-reader
%{_mandir}/man1/lamboot-capcheck.1*
%{_mandir}/man1/lamboot-reader.1*
%endif

%post
%{_prefix}/lib/lamboot-tools/lamboot-inspect-alternative register %{_prefix}/lib/lamboot-tools || :
%systemd_post lamboot-inspect.service

%preun
if [ "$1" -eq 0 ]; then
    %{_prefix}/lib/lamboot-tools/lamboot-inspect-alternative unregister %{_prefix}/lib/lamboot-tools || :
fi
find %{_prefix}/lib/lamboot-tools -type d -name __pycache__ -prune -exec rm -rf {} + 2>/dev/null || :
%systemd_preun lamboot-inspect.service

%postun
%systemd_postun lamboot-inspect.service

%preun -n lamboot-migrate
if [ "$1" -eq 0 ]; then
    # A waiting boot-entry one-shot would call a program that is gone.
    entry=/var/lib/lamboot-tools/boot-entry.armed
    if [ -f "$entry" ] && grep -qx 'tool /usr/bin/lamboot-migrate' "$entry"; then
        /usr/bin/lamboot-migrate boot-entry-armed --disarm ||
            echo "warning: the automatic boot entry could not be canceled; remove $entry" >&2
    fi
    # An armed GRUB removal runs this program at the next boot: cancel it, which
    # removes nothing from the system.
    armed=/var/lib/lamboot-tools/remove-grub.armed.json
    if [ -f "$armed" ] && grep -qF '"/usr/bin/lamboot-migrate"' "$armed"; then
        /usr/bin/lamboot-migrate remove-grub --disarm ||
            echo "warning: the armed GRUB removal could not be canceled; remove $armed" >&2
    fi
fi

%post -n lamboot-toolkit-pve
# /var/log/lamboot and /var/lib/lamboot, so the monitor's unit can open its log.
systemd-tmpfiles --create %{_tmpfilesdir}/lamboot-toolkit-pve.conf >/dev/null 2>&1 || :
cat <<EOF

lamboot-toolkit-pve installed.

Next steps:
  1. Put the VM hookscript where Proxmox can run it, on a storage that allows
     snippets, then check it:
       install -m 0755 %{_datadir}/lamboot-toolkit-pve/lamboot-hookscript.pl \\
           /var/lib/vz/snippets/
       lamboot-pve-setup doctor-hookscript
  2. Create /etc/lamboot/fleet.toml; a sample is in
     %{_docdir}/lamboot-toolkit-pve/examples. See also:
       man lamboot-pve-setup
       https://lamco.ai/products/lamboot-tools/
  3. Run initial inventory:
       lamboot-pve-fleet inventory
  4. To poll VM health on a timer (not enabled by the package):
       systemctl enable --now lamboot-monitor.timer
     or, to poll continuously instead (use one of the two):
       systemctl enable --now lamboot-pve-monitor.service

EOF
exit 0

%changelog
* Sun Dec 27 2026 Lamco Development LLC <office@lamco.io> - 0.10.1-1
- Update to 0.10.1

* Sun Dec 27 2026 Lamco Development LLC <office@lamco.io> - 0.10.0-1
- Update to 0.10.0

* Wed Dec 02 2026 Lamco Development LLC <office@lamco.io> - 0.9.2-1
- Installs beside LamBoot's package: lamboot-inspect is registered through
  update-alternatives; lamboot-nvram and its Python packages are installed
- The vendored lamboot-capcheck is 0.1.2

* Tue Jun 09 2026 Lamco Development LLC <office@lamco.io> - 0.9.1-1
- First public release of the 0.9 line

* Mon Jun 08 2026 Lamco Development LLC <office@lamco.io> - 0.9.0-1
- Boot audit and hygiene: inspect verdicts, NVRAM cleanup, Proxmox migration
  lifecycle

* Wed Jun 03 2026 Lamco Development LLC <office@lamco.io> - 0.8.0-1
- Shell-only re-architecture: the capability auditor and GRUB reader moved to
  their own repositories (lamboot-capcheck, lamboot-reader) and now ship as
  prebuilt static-musl binaries in the new arch-specific lamboot-tools-firmware
  subpackage, pulled in via Recommends from the core package
- lamboot-reader shipped as a standalone CLI; lamboot-capcheck consumed by
  lamboot-doctor and lamboot-migrate (graceful when absent)
- Copyright holder set to Lamco Development LLC
- aarch64 binaries built alongside x86_64
* Wed Apr 22 2026 Lamco Development LLC <office@lamco.io> - 0.2.0-1
- Initial Fedora Copr release
- Core toolkit with 9 shared-library tools
- lamboot-migrate as separate subpackage for users who want just migration
- lamboot-toolkit-pve subpackage for Proxmox VE hosts (4 tools)
- Three-surface documentation (inline help, man pages, website)
