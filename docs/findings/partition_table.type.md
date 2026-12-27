# partition_table.type

<!-- finding-meta
{"id": "partition_table.type", "kind": "finding", "title": "Cannot determine root disk", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "partition_table", "severities": ["error", "warning", "info"], "statuses": ["fail", "pass", "skip", "warn"], "remediation": "command", "risks": ["destructive", "safe"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/partition_table.type/", "needs_review": false}
-->

Reports the partition table type of the disk that holds the root filesystem. UEFI boot needs GPT; MBR works only with BIOS firmware or a compatibility mode.

## Facts

- Tool: `lamboot-diagnose`
- Category: `partition_table`
- Severities it can have: error, warning, info
- Statuses it can have: fail, pass, skip, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Cannot determine root disk` | `findmnt + lsblk could not resolve the root filesystem's parent disk.` |
| error | fail | `Partition table type unknown` | `blkid returned no PTTYPE for <disk>.` |
| warning | warn | `Partition table is MBR` | `Disk <disk> uses MBR. UEFI boot requires GPT for full compatibility.` |
| warning | warn | `Unusual partition table type: <pttype>` | `Disk <disk> uses '<pttype>'.` |
| info | skip | `Partition table check skipped` | `can't read <disk>` |
| info | pass | `Partition table is MBR` | `Disk <disk> uses MBR, which is what a system started in Legacy mode boots from.` |
| info | pass | `Partition table is GPT` | `Disk <disk> uses GPT.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan resolves the root filesystem's disk with findmnt and lsblk, then reads its partition table type from lsblk or blkid. GPT is a pass. MBR is a pass on a machine started in Legacy mode (and on a scanned disk with no ESP partition) and a warning under UEFI, an unreadable or missing type is an error, and any other type (for example a hybrid or BSD label) is a warning. When the scan runs as a normal user and can't read the disk, it reports a skip that says it needs root.

## What to do

The tool's suggestions, by case:

- `Inspect root mount manually.`
- `Convert to GPT+UEFI.`
- `Inspect partition table.`

```console
$ findmnt -n -o SOURCE / && lsblk
$ sudo lamboot-migrate to-uefi --disk <disk>
$ sudo fdisk -l <disk>
```

Risk the tool assigns to the fix: destructive, safe.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`boot_mode.uefi`](boot_mode.uefi.md)
- [`migrate.preflight.hybrid_mbr`](migrate.preflight.hybrid_mbr.md)
- [`migrate.verify.gpt`](migrate.verify.gpt.md)
