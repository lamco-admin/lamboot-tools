# migrate.backup.copy_failed

<!-- finding-meta
{"id": "migrate.backup.copy_failed", "kind": "finding", "title": "The backup isn't on the converted disk", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "backup", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.backup.copy_failed/", "needs_review": false}
-->

A Method B run couldn't put a verified copy of its backup directory on the converted disk. The original is in the live system's memory and is lost at restart, and rollback needs it.

## Facts

- Tool: `lamboot-migrate`
- Category: `backup`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `The backup isn't on the converted disk` | `<MIGRATE_COPY_PROBLEM>. <OPT_BACKUP_DIR> is lost when the live system restarts.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The target's /var or /var/backups isn't mounted, the write failed (read-only, no room), or the copy differs from the backup. Warning; the run exits 2.

## What to do

The tool's suggestion: `Copy the backup to the converted disk before you restart.`

```console
$ sudo mount /dev/sdb1 /mnt
```

Before you restart, make room or make the filesystem writable and run the command the warning prints. It mounts the converted system's root, copies the backup and unmounts it. By hand, mount the root, copy the directory into its var/backups with cp -a, and unmount:

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.rollback.no_backup`](migrate.rollback.no_backup.md)
