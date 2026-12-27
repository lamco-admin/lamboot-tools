# migrate.rollback.no_backup

<!-- finding-meta
{"id": "migrate.rollback.no_backup", "kind": "finding", "title": "No backup directory found", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "rollback", "severities": ["critical"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.rollback.no_backup/", "needs_review": false}
-->

`lamboot-migrate rollback` found no backup directory from a to-uefi run.

## Facts

- Tool: `lamboot-migrate`
- Category: `rollback`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `No backup directory found` | `No previous to-uefi run to roll back from.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The command looks for the latest backup directory. None is critical.

## What to do

The tool's suggestion: `Name the backup with --backup-dir.`

```console
$ sudo lamboot-migrate rollback --backup-dir /var/backups/lamboot/BACKUP
```

Name the backup:

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.rollback.refused`](migrate.rollback.refused.md)
- [`migrate.verify.rollback_ready`](migrate.verify.rollback_ready.md)
