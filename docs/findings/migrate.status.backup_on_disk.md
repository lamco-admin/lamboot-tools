# migrate.status.backup_on_disk

<!-- finding-meta
{"id": "migrate.status.backup_on_disk", "kind": "finding", "title": "A to-uefi backup is on <2>", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "status", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.status.backup_on_disk/", "needs_review": false}
-->

A disk that doesn't hold the running system holds a to-uefi backup of itself, as a Method B conversion leaves it.

## Facts

- Tool: `lamboot-migrate`
- Category: `status`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `A to-uefi backup is on <2>` | `<name> is on a filesystem of <2>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status`, run as root, looks read-only at the filesystems of the other disks. Info.

## What to do

```console
$ sudo lamboot-migrate rollback --backup-dir /var/backups/lamboot-migrate-RUNID
```

To roll that conversion back, name the backup; rollback copies it here first:

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`migrate.rollback.no_backup`](migrate.rollback.no_backup.md)
