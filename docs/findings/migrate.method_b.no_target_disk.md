# migrate.method_b.no_target_disk

<!-- finding-meta
{"id": "migrate.method_b.no_target_disk", "kind": "finding", "title": "Method B requires --disk targeting the VM's root disk", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["critical"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.method_b.no_target_disk/", "needs_review": false}
-->

Method B (from live media) needs --disk to name the disk to convert. From live media the root filesystem is the live USB, not the target.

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
| critical | fail | `Method B requires --disk targeting the VM's root disk` | `When running from live media, findmnt / sees the live USB, not the install target. Specify --disk /dev/sdX explicitly.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The command checks that --disk is set. Missing, or /dev/null, is critical.

## What to do

```console
$ lamboot-migrate to-uefi --dry-run --method B --disk /dev/sdb
```

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.preflight.disk_is_running_root`](migrate.preflight.disk_is_running_root.md)
