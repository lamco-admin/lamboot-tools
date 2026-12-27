# lamboot-toolkit-pve, the Proxmox VE host-side subpackage

This subtree holds the Proxmox VE host-side tools. They are part of the
same `lamboot-tools` repository and ship as the `lamboot-toolkit-pve`
RPM subpackage alongside `lamboot-tools` and `lamboot-migrate` (all
three built from one `packaging/rpm/lamboot-tools.spec`).

## Tools

| Tool | Source | Status |
|---|---|---|
| `lamboot-pve-setup` | authored here | beta |
| `lamboot-pve-fleet` | authored here | experimental |
| `lamboot-pve-migrate` | authored here | experimental |
| `lamboot-pve-monitor` | the LamBoot sources, copied in at release time | beta (the `watch` and `vars-file` modes are experimental) |
| `lamboot-pve-ovmf-vars` | the LamBoot sources, copied in at release time | beta for the build form, experimental for the per-VM verbs |

Every tool answers `--help`, `help`, `help SUBCOMMAND` and `--version`, and
prints its registry as JSON with `--dump-registry`. `lamboot-toolkit help TOOL
SUBCOMMAND` reaches the same pages. The monitor takes no subcommand word. Its
registry names the modes `check`, `watch` and `vars-file`, which you choose
with flags, and `lamboot-pve-monitor help watch` shows one.

## What these tools never do

They never start, stop, reset or reboot a VM, with one exception that you ask
for by name: `lamboot-pve-migrate run --manage-power` (see "Converting a
fleet" below). A tool that needs the VM powered off (`lamboot-pve-migrate
finalize-uefi`, `rollback`) refuses while it runs, with exit 4, and says so;
the power change is yours. Every change to a VM's configuration is one `qm
set`, `qm snapshot` or `qm rollback` call made after the VM's config is saved
under the backup root, and `--dry-run` prints the exact command instead of
running it.

The exception is a separate code path, not a flag on the others. The power
calls are in `pve_qm_power`, in `lamboot-pve-migrate` only. It runs `qm
shutdown VMID --timeout 180` and `qm start VMID`, nothing else (never `qm
stop`), and only for a VM whose typed word, `power-VMID`, was given in this
run. `--yes` doesn't answer that word, `--manage-power` is refused with
`--auto` and with every subcommand but `run`, and `pve_qm_write`, which every
other change goes through, still refuses every power verb. Tests prove each
of those statements.

## Cluster quorum

Nothing is changed on a node whose cluster has no quorum. `setup`, `teardown`
and `fleet setup` name the missing quorum and put `qm`'s own lines behind the
message; fleet says it once before the VMs. `prep-uefi`, `finalize-uefi`,
`run`, `snapshot` and `rollback` stop before their first change, and `run` and
`rollback` before they ask for a confirmation. A dry run prints its plan and
exits 1, because the real run would fail. `preflight` and the monitor only read.

## One hookscript per guest

Proxmox gives a guest one `hookscript:` line. `lamboot-pve-setup setup`
leaves a different hookscript alone. It names it and exits 4. A guest whose
hookscript is the Lamco hook dispatcher, with LamBoot's hook recorded as the
hookscript it chains, counts as attached. `--replace-hookscript` replaces
another hookscript on purpose (the old line stays in the config backup).
`teardown` removes the line only when it is LamBoot's.

`qm set --hookscript` takes a storage volume id (`local:snippets/lamboot-hookscript.pl`),
never a path, so the hookscript must be on a storage with `snippets` content
(`pvesm status --content snippets` lists them). Every node a guest can start on
needs the same file, because an offline migration doesn't check, and Proxmox then
refuses the start with "script ... does not exist". `check` and
`lamboot-pve-fleet inventory` flag that.

## Clones

A clone keeps the `args:` of the VM it came from, so it would read the
source's `/var/lib/lamboot/<VMID>.json`. `check` and `inventory` report a
`-fw_cfg` segment that names another VM's file, and `setup` replaces it.

## Shared config: `/etc/lamboot/fleet.toml`

The schema is `schema_version = 1`; `lamboot-pve-setup --check` lists every
rule. The file is read by the tools of this package and by the LamBoot
hookscript and monitor:

- `lamboot-pve-setup` reads `[fleet].id`, `[roles]."<vmid>"`, `[tags]`; refuses a file it can't parse or whose `schema_version` isn't 1
- `lamboot-pve-fleet` reads `[fleet].id` (for `status`)
- `lamboot-pve-monitor` reads `[monitor]`: `alert_webhook`, `alert_auth_file`, `log_path`, `crash_threshold`
- `lamboot-hookscript.pl` (the LamBoot hookscript) reads `[fleet]`, `[roles]`, `[tags]`, `[hookscript]`

Keys named in older documents that nothing reads (`[monitor].poll_interval_seconds`,
`[fleet].cluster_name`, `[hookscript].config_dir`) have no effect.

## The hookscript

`lamboot-pve-setup` needs the LamBoot hookscript, version 0.8.5 or later, which
uses the fw_cfg file-reference pattern. (The tools still accept 0.8.4; in the
nested lab it blocked a VM start in three of seven failure states.) `setup` checks for the
hookscript's presence and version; refuses to proceed if missing.
`lamboot-pve-setup doctor-hookscript` also checks that the monitor the
hookscript runs at VM stop is installed at the path the hookscript uses.
`--hookscript PATH` has to name a file or a volume that exists: `setup` and
`lamboot-pve-fleet setup` refuse a missing one with exit 7 before they change
anything, and don't fall back to another copy.

## Monitor

`lamboot-pve-monitor` reads each OVMF VM's efidisk without writing to it and
prints a table, one line of JSON (`--json`) or Prometheus text (`--format
prom`). A VM is critical when its crash counter reaches the threshold
(default 3; a counter of 2 is a warning); a guest that never reported a good
boot is `unknown`. A guest can write any LamBoot variable into its own NVRAM,
so the monitor reports what the guest says; it is a health signal, not proof.

- `--exit-code` (one-shot runs) exits 0 when all VMs are healthy or none has
  LamBoot, 1 when the worst is a warning or an unknown, 2 when one is
  critical or its volume can't be read. A usage error also exits 2, with
  nothing on stdout.
- `--watch [SECONDS]` polls in a loop (default 60) and stops on SIGTERM.
  The service `lamboot-pve-monitor.service` runs it; the timer
  `lamboot-monitor.timer` runs the oneshot `lamboot-monitor.service`. Use one
  of the two. They share the state file under a lock, so both together cost a
  poll and never send an alert twice. Both units are installed and left off
  (`systemctl enable --now lamboot-monitor.timer`, or the service), and
  they name the monitor by the directory the install put it in. The monitor
  appends its own record to `/var/log/lamboot/fleet.jsonl` through
  `--log-path`, so a node with no `/var/log/lamboot` starts them.
- `--webhook URL` (the same as `--alert-webhook`; HTTPS only) is told once
  when a VM enters or leaves critical, when a VM appears that wasn't there,
  when a VM that was OVMF isn't any more, and when the OVMF firmware package
  changes version. The first run only records what is there. A delivery that
  failed is tried again at the next poll. `--syslog` also writes these to the
  system log through `logger`.
- `--vars-file FILE` decodes the LamBoot variables of a VARS file (a backup,
  an exported store) with the same reader. On Proxmox a VM's own store is the
  `efidisk0` volume; no `OVMF_VARS_<vmid>.fd` file exists.
- `--format prom [--output FILE]` writes the node_exporter textfile format
  (`lamboot_vm_health`, `lamboot_vm_state`, `lamboot_vm_crash_count`,
  `lamboot_vm_success_seen`, `lamboot_vms`, `lamboot_monitor_last_run_timestamp_seconds`);
  `--output` replaces the file in one rename, mode 0644.
- `--all` is the default and `--vmid` narrows.

## Host status and checks

`lamboot-pve-setup status` reads the host and says what needs attention, namely the
hookscript and its version, whether `fleet.toml` passes the schema rules, a
storage with snippets content, the OVMF firmware files and package version,
`virt-fw-vars`, and how many VMs are set up. `verify-ovmf` is the OVMF part
alone. `lamboot-pve-setup --check [--config FILE]` runs every rule of the
schema (schema 1, `[fleet].id`, VMID keys in `[roles]`, tag-safe role names, HTTPS
webhook, poll interval of at least 60, an existing `config_dir`) and lists
all violations, exiting 4. `setup` keeps refusing a file whose schema isn't
1 with exit 7.

## Auditing a fleet

`lamboot-pve-fleet audit [--cluster] [--tag T] [--vmid N] [--jobs N] [--json]`
lists every VM on the node, or with `--cluster` on every node through `pvesh`
(read only; no ssh), BIOS guests included. The JSON is the usual envelope
plus a `vms` array, one object per VM with `vmid`, `name`, `node`, `status`,
`boot_mode` (`uefi` or `bios`), `machine`, `efidisk`, `efitype`, `ovmf` (the
installed firmware package version, UEFI guests), `integration`,
`migration_ready`, `reason` and `tags`:

    lamboot-pve-fleet audit --json | jq '.vms[] | select(.boot_mode == "bios")'

A BIOS guest is ready to convert when its root disk's storage can snapshot,
the storage has room for an ESP disk, the guest agent answers and the guest's
own `lamboot-migrate preflight` passes; with no agent the reason says
"preflight needed". A guest on another node can't be preflighted from here.
`report --format prom|csv|json [--output FILE]` is the spreadsheet and
Prometheus form of the same inventory. `exec --all -- lamboot-doctor
--dry-run --json` runs a lamboot tool in every running guest whose agent
answers (the documented fleet-wide doctor run); `--jobs N` reads or runs N
guests at once for `audit`, `verify` and `exec`.

## Converting a fleet

`lamboot-pve-migrate preflight VMID...` checks, read only, that each VM boots
SeaBIOS, that its root disk's storage can snapshot, that there is room for the
ESP disk, that a scsi slot is free and, for a running guest with an agent, the
guest's own preflight. Method C's host steps:

1. `prep-uefi --method C` snapshots, then hot-adds the ESP disk in the first
   free slot from `scsi9`. It changes no firmware, machine type or boot order,
   so a guest with an MBR-only root disk keeps booting under BIOS. It prints
   the guest command, `lamboot-migrate to-uefi --method C --esp-disk
   /dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi9`.
2. Inside the guest the tool converts. Shut the guest down.
3. `finalize-uefi` (VM stopped) sets `bios=ovmf`, an `efidisk0` (4m, no
   pre-enrolled keys) and `boot: order=<carrier>;<root>`, seeds the fallback
   boot entry and leaves the machine type alone unless `--machine q35`.
4. You start the VM.

`run VMID...` sequences those steps and the guest conversion through the guest
agent, then `lamboot-diagnose` after the guest is back. Without
`--manage-power` it stops at every power change with the exact `qm` command
(exit 2) and continues with `run VMID --resume`; `--guest-done` tells it the
conversion inside the guest was done by hand. With `--manage-power` it shuts
the guest down and starts it, after the word `power-VMID` is typed for each VM.
State is in `/var/lib/lamboot/migrate/VMID.json` (mode 0600; a file that names
another VM is refused). The named operation is confirmed with `--yes` or by
typing `convert`; `--dry-run` prints the plan.

## Per-VM OVMF variable stores

`lamboot-pve-ovmf-vars list|export|import|apply|reset VMID` works on a VM's
`efidisk0`: `list` shows it, `export` copies it to a file (read only, so a
running VM is fine), `import` and `apply` write a variable store of the same
size over a stopped VM's efidisk after saving the old content, and `reset`
recreates `efidisk0` from the template with the same storage, efitype,
pre-enrolled-keys setting and format (a qcow2 efidisk stays qcow2). Proxmox
puts the old volume in the next free `unusedN` slot; `reset` reads the
configuration back and names that slot and volume, and suggests no delete
command it can't tie to the old volume. The default build form (`--cert`,
`--output`) is unchanged.

## Samples

`pve/samples/` holds `fleet.toml.example` (it passes `--check`), a daily
report-only `lamboot-doctor-fleet` service and timer, and a logrotate snippet
for `fleet.jsonl` and `hookscript.log`.

## Not in 0.10.0

- A `template VMID` subcommand of `lamboot-pve-setup` (a template with `bios=ovmf`, an efidisk
  and the hookscript) and template auto-configuration are planned for 0.13.0, after the clone test. Until then
  `lamboot-pve-setup setup` per VM and `lamboot-pve-fleet setup` are the way.
- A fleet aggregator, sampler and UI, the `lamboot-schemas` crate and
  automated rollback on a crash loop are planned for 0.13.0. Prometheus text
  from `--format prom` plus Grafana is the view until then.
- A version conversion in `lamboot-pve-ovmf-vars` isn't built. If the lab shows a
  need, it will be `convert --to-4m`.

## Not lab-verified

These statements about Proxmox behavior come from reading, not from a lab run
on every storage type, and are marked so until one confirms them:

- `qm config` prints a description percent-encoded, one line (the nested lab saw it).
- `qm config` applies pending changes by default and may print them in a `[PENDING]` section (the tools handle both).
- On LVM-thin and ZFS a stopped VM's efidisk volume may be inactive, so `finalize-uefi` skips seeding with a reason (nothing is activated).
- Reading a running VM's efidisk by two raw reads, or by `qemu-img convert -U` for qcow2.
- `qm` needs root on a real node.
- The shape of `pvesh get /cluster/resources --type vm` and of `/nodes/N/qemu/ID/config` (from the API documentation; no capture yet).
- The OVMF firmware file names and package names on Proxmox VE 8 and 9 (`pve-edk2-firmware-ovmf`).
- That a QEMU SCSI disk appears in the guest as `/dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsiN`.
- That `qm shutdown --timeout 180` and `qm start` behave as `run --manage-power` expects.

## Tools inherit

- Shared library from `lamboot-tools` (same `lamboot-toolkit-lib.sh` +
  `lamboot-toolkit-help.sh`); the tools look in `/usr/lib/lamboot-tools` and
  `/usr/local/lib/lamboot-tools`, or in `LAMBOOT_LIB_DIR`, and say what to do
  when it isn't there (exit 7)
- Unified JSON schema v1
- The suite's global flags and exit codes (`lamboot-tools(7)`); the monitor and
  the OVMF builder take the subset their `--help` lists, and exit with the
  codes it names
