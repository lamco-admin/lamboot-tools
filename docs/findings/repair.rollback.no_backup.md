# repair.rollback.no_backup

<!-- finding-meta
{"id": "repair.rollback.no_backup", "kind": "finding", "title": "No repair run to roll back", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_rollback", "severities": ["info"], "statuses": ["skip"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.rollback.no_backup/", "needs_review": false}
-->

`lamboot-repair rollback` found no backup directory of a repair run, so there is nothing to undo.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_rollback`
- Severities it can have: info
- Statuses it can have: skip
- Emitted from: `tools/lamboot-repair`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `No repair run to roll back` | `There is no backup directory of a repair run.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool looks in the backup root for directories named lamboot-repair followed by a run id and keeps the newest one that is private to the user and complete. The finding is info and the exit code is 3.

## What to do

```console
$ sudo lamboot-backup list
$ sudo lamboot-repair rollback --backup-dir /path/to/backups
```

A backup exists only after a run that changed something. List what there is, or name another backup directory:

## What the tool won't do for you

Without a backup the tool restores nothing and guesses at nothing.

## Related findings

- [`repair.rollback.nothing`](repair.rollback.nothing.md)
- [`repair.rollback.done`](repair.rollback.done.md)
