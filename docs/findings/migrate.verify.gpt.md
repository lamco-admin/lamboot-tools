# migrate.verify.gpt

<!-- finding-meta
{"id": "migrate.verify.gpt", "kind": "finding", "title": "Check 2: Disk type unknown", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "verify", "severities": ["error", "warning", "info"], "statuses": ["fail", "pass", "skip"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.verify.gpt/", "needs_review": false}
-->

Check 2: the disk that holds / must have a GPT partition table.

## Facts

- Tool: `lamboot-migrate`
- Category: `verify`
- Severities it can have: error, warning, info
- Statuses it can have: fail, pass, skip
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Check 2: Disk is NOT GPT` | `Partition table on <disk> is '<pttype>' (expected gpt).` |
| warning | skip | `Check 2: Disk type unknown` | `Couldn't work out which disk holds / (findmnt or lsblk failed), so its partition table type isn't known.` |
| warning | skip | `Check 2: Disk type unknown` | `lsblk couldn't read the partition table type of <disk>.` |
| info | pass | `Check 2: Disk is GPT` | `Partition table on <disk> is GPT.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

verify finds the root disk with findmnt and lsblk, then reads its partition table type. gpt is info; any other type is an error. A disk it can't resolve or read is a warning skip.

## What to do

The tool's suggestions, by case:

- `Run lamboot-migrate verify as root.`
- `Run lamboot-migrate to-uefi.`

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
  ✓ Check 2: Disk is GPT — Partition table on /dev/sda is GPT.
```

From `lamboot-migrate verify` on a Fedora 45 guest fixture.

## Related findings

- [`partition_table.type`](partition_table.type.md)
- [`migrate.status.partition_table`](migrate.status.partition_table.md)
