# backup.delete.complete

<!-- finding-meta
{"id": "backup.delete.complete", "kind": "finding", "title": "Deleted <RES_ID>", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.delete.complete/", "needs_review": false}
-->

`lamboot-backup delete` removed a snapshot and logged it.

## Facts

- Tool: `lamboot-backup`
- Category: `backup`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-backup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Deleted <RES_ID>` | `<path>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

After the confirmation the tool removed the snapshot and appended to delete.log in the store. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

`lamboot-backup delete` asks for confirmation before it removes anything, and `--dry-run` removes nothing.

## Related findings

- [`backup.delete.declined`](backup.delete.declined.md)
- [`backup.list.snapshot`](backup.list.snapshot.md)
