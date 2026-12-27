# backup.show.parsed

<!-- finding-meta
{"id": "backup.show.parsed", "kind": "finding", "title": "Snapshot displayed", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.show.parsed/", "needs_review": false}
-->

`lamboot-backup show` displayed a snapshot or a backup directory.

## Facts

- Tool: `lamboot-backup`
- Category: `backup`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-backup`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Snapshot displayed` |  |
| info | pass | `Backup directory displayed` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool read the snapshot file or the backup directory's info file and printed its fields. Info.

## What to do

```console
$ lamboot-backup list
$ lamboot-backup show LABEL
```

Name the snapshot, a label from the list, a run id or a path:

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`backup.list.snapshot`](backup.list.snapshot.md)
