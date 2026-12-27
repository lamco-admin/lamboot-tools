# backup.list.snapshot

<!-- finding-meta
{"id": "backup.list.snapshot", "kind": "finding", "title": "<id>", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.list.snapshot/", "needs_review": false}
-->

One snapshot or backup directory in the store, with its date, the tool that made it and whether it verified.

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
| info | pass | `<id>` | `<date> <tool> <kind>, verified: <verdict>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`lamboot-backup list` reads the backup store and the backup root and prints one info finding per entry.

## What to do

```console
$ lamboot-backup list
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`backup.list.empty`](backup.list.empty.md)
- [`backup.verify.ok`](backup.verify.ok.md)
