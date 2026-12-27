# migrate.preflight.disk_is_running_root

<!-- finding-meta
{"id": "migrate.preflight.disk_is_running_root", "kind": "finding", "title": "--disk holds the running system", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["critical"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.disk_is_running_root/", "needs_review": false}
-->

With Method B (from live media) the --disk must not be the disk the live system runs from, and it is.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `--disk holds the running system` | `Method B converts a disk the live media was not started from, and <disk> holds the running system.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The preflight compares --disk with the root disk of the running system. A match under Method B is critical.

## What to do

The tool's suggestion: `Name the target disk, not the live media's own disk.`

Name the target disk, not the disk of the live media.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.preflight.disk_not_root`](migrate.preflight.disk_not_root.md)
