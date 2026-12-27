# migrate.status.partition_table

<!-- finding-meta
{"id": "migrate.status.partition_table", "kind": "finding", "title": "Partition table: <pttype>", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "status", "severities": ["warning", "info"], "statuses": ["pass", "skip"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.status.partition_table/", "needs_review": false}
-->

The partition table type of the system disk.

## Facts

- Tool: `lamboot-migrate`
- Category: `status`
- Severities it can have: warning, info
- Statuses it can have: pass, skip
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | skip | `Partition table: unknown` | `lsblk couldn't read the partition table type of <disk>.` |
| info | pass | `Partition table: <pttype>` | `Disk <disk> uses <pttype>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

status reads it with lsblk. A type is info. An unreadable table is a warning skip.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`partition_table.type`](partition_table.type.md)
- [`migrate.verify.gpt`](migrate.verify.gpt.md)
