# migrate.preflight.ntfs_unchecked

<!-- finding-meta
{"id": "migrate.preflight.ntfs_unchecked", "kind": "finding", "title": "An NTFS partition was not looked into", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.ntfs_unchecked/", "needs_review": false}
-->

A partition is NTFS and preflight didn't look into it.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `An NTFS partition was not looked into` | `<ntfs_part> on <disk> is NTFS. A real run mounts it read-only to look for a Windows install and refuses if it finds one; preflight mounts nothing.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

A real run mounts the partition read-only and refuses if it finds a Windows install; preflight mounts nothing. Warning.

## What to do

The tool's suggestion: `Check by hand whether <ntfs_part> holds Windows.`

Check by hand whether the partition holds Windows.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.preflight.windows_present`](migrate.preflight.windows_present.md)
