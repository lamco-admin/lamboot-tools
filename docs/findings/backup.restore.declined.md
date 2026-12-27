# backup.restore.declined

<!-- finding-meta
{"id": "backup.restore.declined", "kind": "finding", "title": "Restore declined", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["info"], "statuses": ["skip"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.restore.declined/", "needs_review": false}
-->

The restore confirmation wasn't given, so nothing was changed. Without a terminal that is the result unless `--yes` or `--force` answers it.

## Facts

- Tool: `lamboot-backup`
- Category: `backup`
- Severities it can have: info
- Statuses it can have: skip
- Emitted from: `tools/lamboot-backup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `Restore declined` | `Nothing was changed.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The confirmation wasn't given: the word wasn't typed, input ended, or no `--yes` or `--force` was passed. Info skip, exit code 5, which tells a script the run needs confirmation, not that it failed.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-backup restore asks for confirmation before it writes, and `--dry-run` writes nothing.

## Related findings

- [`backup.restore.complete`](backup.restore.complete.md)
