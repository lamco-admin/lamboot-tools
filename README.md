# lamboot-tools

**Find out why a Linux machine doesn't boot, fix it, and change its boot setup
safely. It works with any UEFI bootloader.**

lamboot-tools is a set of command-line tools for the UEFI boot chain: Diagnosis,
repair, backup, boot entries, the EFI system partition, BIOS to UEFI conversion,
unified kernel images and Secure Boot keys. You don't need LamBoot to use it.
GRUB, systemd-boot, rEFInd, Limine or no boot manager at all: The tools work on
what every UEFI system has, its firmware entries, its EFI system partition, its
kernels and its keys.

```bash
sudo lamboot-diagnose        # what's wrong, and how to fix it; changes nothing
sudo lamboot-backup save     # keep the boot configuration before you change it
sudo lamboot-doctor          # go through the fixes one by one
```

## Works with your bootloader

| Bootloader | What the tools do with it, beyond the checks every system gets |
|---|---|
| **GRUB** | Read `grub.cfg`, compare its kernel command lines with what's installed, find an ESP `grub.cfg` that points at the wrong filesystem, and name a GRUB that a package update brought back |
| **systemd-boot** | Check `loader.conf` and every boot loader entry, and find kernels without an entry |
| **Unified kernel images** | Build, sign, verify, measure and install them, and check the ones the firmware starts without a boot manager |
| **shim** | Recognize it by its content, check the loader behind it and the enrolled keys, and restore it as the fallback |
| **rEFInd, Limine, Windows Boot Manager** | Recognize them, check their files and firmware entries, and leave them alone |
| **LamBoot** | All of this, and its boot log, trust log and health state |
| **Anything else** | The firmware entries, ESP, kernels, `fstab` and keys are checked the same way. The loader is reported as one the scan can't name, not as an error |

Only a few commands are about LamBoot itself: `lamboot-inspect`,
`lamboot-migrate to-lamboot`, `lamboot-esp deploy`, and the Proxmox tools that
set up and watch LamBoot guests.

## What you can do with it

| You want to | Start with |
|---|---|
| Know why a system doesn't boot, or whether it will | `sudo lamboot-diagnose` |
| Fix boot entries, the fallback loader, `fstab` or the ESP | `sudo lamboot-repair preview`, then `sudo lamboot-repair` |
| Repair a disk that doesn't boot from another system | `sudo lamboot-repair --offline /dev/sdX` |
| Save the boot configuration and put it back | `sudo lamboot-backup save`, `list`, `restore` |
| Clear out dead and duplicate firmware entries | `sudo lamboot-nvram inventory`, then `clean` |
| See what fills the EFI system partition, and clean it | `sudo lamboot-esp inventory --files`, then `clean` |
| Move a BIOS install to UEFI, and back again | `sudo lamboot-migrate preflight`, then `to-uefi`, `rollback` |
| Boot a unified kernel image, rebuilt at every kernel update | `sudo lamboot-migrate to-uki` |
| Make, enroll, back up and use your own Secure Boot keys | `lamboot-signing-keys` |
| Look after the boot setup of Proxmox VE guests | `lamboot-pve-fleet`, `lamboot-pve-migrate` |

`to-uefi` installs GRUB by default, or systemd-boot or LamBoot with
`--bootloader`.

## What a scan looks like

A Fedora 45 virtual machine with systemd-boot, shortened:

```
bootloader:
  ✓ systemd-boot present on ESP — /boot/efi/EFI/systemd/systemd-bootx64.efi (158 KiB)
  ✓ Boot layout: systemd-boot — Kernels come from: <id>/<version>/linux directories, 3 BLS entries. ESP at /boot/efi.
  ✓ loader.conf is valid — /boot/efi/loader/loader.conf has 1 key(s), each with a value systemd-boot reads.

bls:
  ✓ 3 BLS entries, all valid
  ✓ Every installed kernel has a boot entry — 3 kernel(s) checked against 3 entries.

secure_boot:
  ⚠ Secure Boot is disabled — The firmware doesn't verify what it boots, so an unsigned or tampered boot binary runs unchecked.
      Fix: Review the Secure Boot state and keys
      Run: sudo lamboot-signing-keys status

Result: 29 passed, 2 warning, 0 failed, 10 skipped (41 checks)
Next: lamboot-signing-keys status
```

Every finding has an id and a page that says what it means, how it's decided and
how to fix it: `lamboot-toolkit explain secure_boot.enabled`. With `--json` every
tool prints the same envelope, for scripts and monitoring.

## Configurations it knows

- **Distributions:** The families of Debian and Ubuntu, Fedora and RHEL,
  openSUSE, and Arch, with their own package names, paths and boot tools.
- **ESP:** At `/boot/efi`, `/efi` or `/boot`, on its own disk, or not mounted.
- **Kernels:** In `/boot`, on the ESP, in boot loader entries or in unified
  kernel images, with a separate `/boot` and with btrfs subvolumes.
- **Secure Boot:** On, off, in setup or audit mode, with shim and machine owner
  keys or with your own key hierarchy.
- **Disks that aren't running:** `--offline` works on another disk, a stopped
  guest's disk or an image, and `--efidisk` on a virtual machine's variable
  store, for the subcommands that say so in their help.
  `lamboot-repair --offline` restores boot entries and the boot order. It
  doesn't yet restore a missing fallback loader or an `fstab` line, and it
  doesn't open a system inside LVM or encryption. The tools say what they
  couldn't check.
- **Init systems:** systemd, and OpenRC for the parts that need no unit.
- **Virtual machines:** OVMF guests, and Proxmox VE hosts and clusters.

**What has been run.** Builds of this release ran on virtual machines before it
was published: On Debian, Ubuntu, Fedora, openSUSE and Arch with GRUB, on Fedora
and Arch with systemd-boot, on Arch with unified kernel images only, on Artix
with OpenRC, and on Proxmox VE 9. Conversions from BIOS and their rollback ran on
Debian, Ubuntu, Fedora and openSUSE. rEFInd, Limine and Windows are recognized by
their files, and no release test has booted a machine with them. The `aarch64`
binaries are built and haven't run on a real machine.

## Careful with your system

- The tools that change the boot configuration take a backup first, and refuse
  to go on when it can't be written.
- `--dry-run` shows the plan and changes nothing.
- A step that could leave the system without a way to boot asks for a typed
  word, or is refused with the reason.
- A run that ends halfway says so with its exit code and names what's left.

## Installation

From a source checkout or a release tarball:

```bash
sudo make install            # core suite and man pages
sudo make install-pve        # optional: Proxmox VE companion
sudo make uninstall          # removes everything the two installs added
```

`make install` names any older copy of a tool that `PATH` would find first. It
also installs the post-boot verdict service `lamboot-inspect.service` and
enables it when it runs as root on a running systemd; the service does nothing
on a host that never booted LamBoot.

A Proxmox VE node has no `make`. Install the `lamboot-toolkit-pve` package from
apt.lamco.ai, or run `sudo PREFIX=/usr scripts/install-pve` from the release
tarball: It needs only `sh`, `sed`, `awk` and `install`.

Packages for the same release are built for Debian and Ubuntu, Fedora,
openSUSE, AlmaLinux and Arch Linux. The repository addresses and the
install commands for each are on the website's Install page. On Enterprise
Linux 10, enable EPEL first: `lamboot-migrate` needs `gdisk`, which that
release has only there.

**Running from a checkout.** A tool run as root loads its library only
from a directory that root owns and no other user can write to, so a
checkout in your home directory is refused with exit 7. To read help or
a registry without installing, run as a normal user and point the tool at
the checkout's library:

```bash
LAMBOOT_LIB_DIR=$PWD/lib ./tools/lamboot-diagnose --help
LAMBOOT_LIB_DIR=$PWD/lib ./tools/lamboot-diagnose --dump-registry
```

`--dump-registry` prints the tool's subcommands, arguments and examples as
JSON. Use only read-only forms like these from a checkout.

**With LamBoot's own package.** The toolkit ships a copy of
`lamboot-inspect`, and so do LamBoot's packages. The two install together.
Each registers its copy through `update-alternatives` (an install script
on Arch), and the newer one is the `lamboot-inspect` on `PATH`.

## The tools

Install `lamboot-tools` for the core suite. The `lamboot-toolkit-pve`
package adds the Proxmox VE companion tools.

### Core

| Tool | Purpose |
|---|---|
| `lamboot-diagnose` | Read-only scan of the UEFI boot chain across 11 categories, with a remediation for each finding |
| `lamboot-esp` | ESP health check, inventory, stale-file cleanup, and deploy (also against an offline disk) |
| `lamboot-nvram` | UEFI boot-entry (`Boot####`, `BootOrder`) inventory, dead-entry cleanup and restore, online or against an OVMF VARS image |
| `lamboot-backup` | Save, restore, show, list, verify and delete UEFI boot-configuration snapshots (NVRAM, boot order, Secure Boot state) |
| `lamboot-repair` | Diagnose, plan, confirm, execute and verify boot repair, online or against an offline disk |
| `lamboot-migrate` | BIOS to UEFI conversion, cross-bootloader migration to LamBoot, post-conversion verification, rollback |
| `lamboot-doctor` | Guided wrapper that chains diagnose, a policy, and repair or ESP cleanup |
| `lamboot-uki-build` | Build, inspect, sign and verify Unified Kernel Images |
| `lamboot-signing-keys` | Secure Boot key lifecycle: Generate, rotate, inspect, MOK enrollment, OVMF VARS, signing |
| `lamboot-inspect` | Deep inspection of LamBoot's boot health and trust-log files |
| `lamboot-toolkit` | The dispatcher: `list`, `status`, `run`, `doctor`, `explain`, `verify`, `version`, `help` |

Two prebuilt binaries ship in the same package: `lamboot-capcheck`
(capability and firmware-quirk audit) and `lamboot-reader` (GRUB and boot
entry reader). `lamboot-doctor` and `lamboot-migrate` use `lamboot-capcheck` when it's
present.

### Proxmox VE companion (`lamboot-toolkit-pve`)

| Tool | Purpose |
|---|---|
| `lamboot-pve-setup` | Per-VM LamBoot integration (hookscript and VM configuration) on a Proxmox host |
| `lamboot-pve-fleet` | Fleet inventory, setup, status, report, verify and exec across VMs |
| `lamboot-pve-migrate` | Host-side BIOS to UEFI migration steps for a guest: Snapshot, prepare, finalize, rollback |
| `lamboot-pve-monitor` | Reads each VM's LamBoot boot-health variables from the host. The healthy state needs the guest to run `lamboot-mark-success` |
| `lamboot-pve-ovmf-vars` | Builds an OVMF VARS file with LamBoot's certificate enrolled in db |

Start with `lamboot-toolkit status` to see what's installed, or run
`<tool> --help` for any tool.

## Subcommands at a glance

```
lamboot-diagnose      scan · explain · help
lamboot-esp           check · inventory · clean · deploy · mount · repair
lamboot-nvram         inventory · clean · restore
lamboot-backup        save · restore · show · list · verify · delete
lamboot-repair        repair · run · preview · rollback
lamboot-doctor        check · clean · restore · help
lamboot-migrate       to-uefi · to-lamboot · to-uki · verify · rollback ·
                      preflight · remove-grub ·
                      remove-grub-armed · boot-entry-armed · status
lamboot-uki-build     build · inspect · sign · verify · measure · install ·
                      remove · install-hook
lamboot-signing-keys  generate · rotate · inspect · status · mok-enroll ·
                      mok-list · mok-delete · ovmf-vars ·
                      generate-hierarchy · sign-binary · export · enroll ·
                      backup · restore-backup · sbat-bump ·
                      mok-enrollment-wizard
lamboot-inspect       trust-log · boot-log · summary · verify · dump · show ·
                      diagnose · history · diff · attest
lamboot-toolkit       list · status · run · doctor · explain · update ·
                      verify · version · help
lamboot-pve-setup     setup · teardown · check · doctor-hookscript · status ·
                      verify-ovmf
lamboot-pve-fleet     audit · inventory · setup · status · report · verify ·
                      exec
lamboot-pve-migrate   snapshot · prep-uefi · finalize-uefi · preflight · run ·
                      rollback
lamboot-pve-monitor   check · watch · vars-file
lamboot-pve-ovmf-vars build · list · export · import · apply · reset
```

`lamboot-diagnose`, `lamboot-repair` and `lamboot-doctor` run their
default action when you give no subcommand. Each subcommand documents its
own arguments with `<tool> help <subcommand>` and in the tool's man page.
The monitor's three names are its modes, reached with flags and not typed as
words.

## Changing the boot chain

- **BIOS to UEFI:** `lamboot-migrate to-uefi` converts a BIOS install.
  `preflight` runs every check first and changes nothing. A disk with no room
  is converted from live media, or with its ESP on a second disk. The
  conversion keeps Legacy boot where it can and says so where it can't. The
  migration guide on the website has the layouts, the rescue steps and what
  isn't proven yet.
- **Removing GRUB:** `lamboot-migrate to-lamboot --remove-grub` installs
  LamBoot and arms the removal. GRUB goes at the first boot where LamBoot
  proves itself; `lamboot-migrate remove-grub status` shows the state,
  `--disarm` cancels and `rollback` puts GRUB back. `--remove-grub=now`
  removes it at once and asks for a typed word that no flag answers. Where
  GRUB's packages can't go without shim, GRUB is disabled and its packages
  stay. The shim files in the distribution's ESP directory are kept.
- **Unified kernel images:** `lamboot-migrate to-uki` builds, signs and places
  an image for the running system and sets up the hook that rebuilds it at
  kernel updates. `lamboot-uki-build install`, `remove`, `measure` and
  `install-hook` do the single steps. systemd-boot, LamBoot and rEFInd list the
  image; GRUB doesn't, and there `to-uki` prints the firmware-entry commands.
- **Secure Boot keys:** `lamboot-signing-keys` generates, exports, enrolls,
  backs up and restores keys. MOK enrollment ends at the MokManager screen on
  the console, so it can't run fully unattended. The MokManager step was checked
  by hand on earlier test VMs; the automated test lab doesn't cover it.
- **Snapshots:** `lamboot-backup save LABEL` keeps them in a store that `list`,
  `show`, `verify`, `restore` and `delete` work on. A sample systemd service
  and timer for a daily save are in the installed examples.
- **Proxmox clusters:** `lamboot-pve-setup`, `-fleet` and `-migrate` change
  nothing on a node without cluster quorum, and their dry runs say so.
- **Fleet health:** `lamboot-monitor.service` and
  `lamboot-pve-monitor.service` are installed and left off.

## Common interface

Every shell and Python tool of the toolkit shares one command shape:

```
<tool> [GLOBAL FLAGS] [SUBCOMMAND] [ARGS]
```

**Universal flags**, accepted by every tool except the three that come from
the LamBoot sources (`lamboot-inspect`, `lamboot-pve-monitor`,
`lamboot-pve-ovmf-vars`), which have their own options:

| Flag | Effect |
|---|---|
| `--help`, `-h` | Show help (the tool's, or a subcommand's) |
| `--version` | Print the tool and toolkit versions |
| `--json` | Print the JSON envelope (schema v1) on stdout |
| `--json-schema` | Print the JSON Schema of that envelope |
| `--verbose`, `-v` | Print informational output beyond the default |
| `--quiet`, `-q` | Print only warnings and errors |
| `--no-color` | Disable color (automatic when stdout isn't a terminal; honors `NO_COLOR`) |
| `--dry-run` | Print what would change and change nothing |
| `--yes`, `-y` | Answer the confirmation of the operation named on the command line |
| `--force` | Answer routine questions; see each command for what else it does |
| `--auto` | Run routine steps unattended; it doesn't answer the confirmation of the named operation unless the command says so |
| `--offline DISK` | Operate on an unmounted disk or image, where the tool has an offline form |
| `--suggest-next-command` | Print the recommended follow-up command |

`--yes` answers the confirmation of the one operation you typed. It
doesn't answer a confirmation for anything the command line didn't name.
That stays a typed word, for example a rollback onto the disk the running
system is on, immediate GRUB removal, or a critical step in `lamboot-doctor`.
`lamboot-repair` takes `--auto` for its plan and for unmounting the ESP, and
`lamboot-backup restore` takes `--force`. `lamboot-nvram clean --apply` and
`restore --apply` run without a question when no terminal is on standard
input. A typed word can be piped in; off a terminal the tool waits 120 seconds
(`LAMBOOT_CONFIRM_TIMEOUT`) and declines. `<tool> help <subcommand>` says what
answers each question.

**Exit codes**, the same across the suite:

| Code | Meaning |
|---|---|
| 0 | Success |
| 1 | Fatal error, including a usage error |
| 2 | Partial: Some operations succeeded and some failed, or a finding at the failing severity |
| 3 | Nothing to do: Already in the requested state |
| 4 | Refused by a safety check; nothing changed |
| 5 | You declined an interactive confirmation |
| 6 | The operation doesn't apply to this system |
| 7 | A required tool or capability is missing, or the command needs root and doesn't have it |
| 8 | Another lamboot run holds the lock |
| 127 | The shared library couldn't be loaded |

The full table, with examples, is in the exit-codes reference on the
website and in `man lamboot-tools`.

## Versioning

lamboot-tools uses a hybrid version model: One toolkit version bundles a
version for each tool. Each tool reports both with `--version`:

```
$ lamboot-diagnose --version
lamboot-diagnose 0.8.1 (lamboot-tools 0.10.1)
```

The toolkit version is the release tag. A tool's own version changes when
that tool changes. The JSON output schema has its own `schema_version`
(currently `v1`).

## Requirements

- bash 4.3 or later
- GNU coreutils or uutils coreutils
- util-linux (findmnt, lsblk, blkid, mountpoint)
- efibootmgr
- gawk
- Python 3.9 or later for `lamboot-nvram`, `lamboot-inspect` and the
  Proxmox monitor (the RPM package requires 3.9; older versions aren't
  tested)

**Optional**, per tool:

- dosfstools: ESP filesystem check (`lamboot-esp`, `lamboot-repair`)
- gdisk (sgdisk): Partition-table conversion (`lamboot-migrate`)
- python3-virt-firmware (virt-fw-vars): Offline VM NVRAM (`lamboot-backup`, `lamboot-nvram`, `lamboot-repair`, `lamboot-pve-ovmf-vars`)
- qemu-utils (qemu-nbd): Offline VM disk access (`lamboot-repair`)
- sbsigntool (sbsign, sbverify) and openssl: UKI and key signing (`lamboot-uki-build`, `lamboot-signing-keys`)
- systemd-ukify: The `ukify` backend of `lamboot-uki-build`; binutils (objcopy) for the `objcopy` backend

## Documentation

- **Website:** <https://lamco.ai/products/lamboot-tools/>
- **Releases:** <https://github.com/lamco-admin/lamboot-tools/releases> (signed release tarballs)
- **Repository:** <https://github.com/lamco-admin/lamboot-tools>
- **Man pages:** `man lamboot-diagnose` and one page for each tool, `man lamboot-tools` for the suite overview and `man lamboot-tools-schema` for the JSON schema
- **Help:** `<tool> --help`, and `<tool> help <subcommand>` for the arguments and examples of one subcommand
- **Finding pages:** `lamboot-toolkit explain <finding-id>` prints the page of one finding where the finding pages are installed (a source checkout has them)

## Related

- [LamBoot](https://lamco.ai/products/lamboot/): Our memory-safe UEFI bootloader. The tools don't need it.

## About

lamboot-tools is developed by **Lamco Development LLC**
(<https://lamco.ai/about/>) and is licensed under **MIT OR Apache-2.0**.
