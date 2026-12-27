# migrate.preflight.disk_not_root

<!-- finding-meta
{"id": "migrate.preflight.disk_not_root", "kind": "finding", "title": "--disk isn't the disk the system is running from", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["critical"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.disk_not_root/", "needs_review": false}
-->

With Method A (in place) the --disk must be the disk the system runs from, and it isn't.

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
| critical | fail | `--disk isn't the disk the system is running from` | `Method A converts the running system's disk, and <disk> isn't it.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The preflight compares --disk with the root disk. A mismatch under Method A is critical.

## What to do

The tool's suggestion: `Boot live media and use --method B for another disk.`

```console
$ lamboot-migrate to-uefi --dry-run --method B --disk /dev/sdb
```

Use the disk the system runs from, or boot live media and choose Method B:

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.preflight.disk_is_running_root`](migrate.preflight.disk_is_running_root.md)
- [`migrate.method_b.no_target_disk`](migrate.method_b.no_target_disk.md)
