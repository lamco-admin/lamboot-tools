# backup.list.empty

<!-- finding-meta
{"id": "backup.list.empty", "kind": "finding", "title": "No backups found", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["info"], "statuses": ["skip"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.list.empty/", "needs_review": false}
-->

The backup store holds nothing.

## Facts

- Tool: `lamboot-backup`
- Category: `backup`
- Severities it can have: info
- Statuses it can have: skip
- Emitted from: `tools/lamboot-backup`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `No backups found` | `Nothing in <BK_STORE> or <BK_ROOT>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`lamboot-backup list` found no snapshots in the store or the backup root. Info skip.

## What to do

```console
$ lamboot-backup save
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`backup.list.snapshot`](backup.list.snapshot.md)
