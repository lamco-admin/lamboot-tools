# migrate.preflight.hybrid_mbr

<!-- finding-meta
{"id": "migrate.preflight.hybrid_mbr", "kind": "finding", "title": "Hybrid MBR detected", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["critical"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.hybrid_mbr/", "needs_review": false}
-->

The disk has both a GPT and non-protective MBR partitions. A hybrid MBR is fragile, and the conversion refuses it.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `Hybrid MBR detected` | `The disk has both GPT and non-protective MBR partitions. Rod Smith calls hybrid MBRs 'flaky and dangerous.'` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The preflight reads the partition table type and counts the MBR partitions. A GPT disk with more than one MBR partition is critical.

## What to do

The tool's suggestion: `Manual cleanup required.`

Clean up the hybrid MBR by hand (gdisk can rebuild a protective MBR) before you retry.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`partition_table.type`](partition_table.type.md)
