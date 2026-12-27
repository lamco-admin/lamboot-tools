# migrate.verify.esp_partition

<!-- finding-meta
{"id": "migrate.verify.esp_partition", "kind": "finding", "title": "Check 3: Can't list partitions", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "verify", "severities": ["critical", "warning", "info"], "statuses": ["fail", "pass", "skip"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.verify.esp_partition/", "needs_review": false}
-->

Check 3: some partition must have the EFI System Partition type (EF00).

## Facts

- Tool: `lamboot-migrate`
- Category: `verify`
- Severities it can have: critical, warning, info
- Statuses it can have: fail, pass, skip
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `Check 3: No ESP partition found` | `No partition on any disk has the EFI System Partition type (EF00).` |
| warning | skip | `Check 3: Can't list partitions` | `lsblk is missing or failed, so the partitions and their types can't be read.` |
| warning | skip | `Check 3: Can't tell whether an ESP exists` | `lsblk reports no partition types on this system and sgdisk isn't installed, so the partition tables can't be read. Install gdisk (the sgdisk program) and run verify again.` |
| warning | skip | `Check 3: Can't read a partition table` | `sgdisk -p failed on <d>, so whether it holds an ESP isn't known.` |
| info | pass | `Check 3: ESP partition present (type EF00)` | `ESP is <found><found_parent>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

verify reads partition types with lsblk, and with sgdisk when lsblk reports none. Found is info. None on any disk is critical. A missing lsblk or sgdisk, or a partition table it can't read, is a warning skip that names the tool to install or says it needs root.

## What to do

The tool's suggestions, by case:

- `Install util-linux (lsblk).`
- `Install gdisk (sgdisk).`
- `Run lamboot-migrate verify as root.`
- `Create an ESP via lamboot-migrate to-uefi.`

```console
$ sudo lamboot-migrate to-uefi
```

Also useful:

```console
$ lamboot-migrate to-uefi --dry-run
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Example output

```text
  ✓ Check 3: ESP partition present (type EF00) — ESP is /dev/sda1 on /dev/sda.
```

From `lamboot-migrate verify` on a Fedora 45 guest fixture.

## Related findings

- [`esp.partition.type_guid`](esp.partition.type_guid.md)
- [`repair.esp.not_found`](repair.esp.not_found.md)
