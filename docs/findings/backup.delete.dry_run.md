# backup.delete.dry_run

<!-- finding-meta
{"id": "backup.delete.dry_run", "kind": "finding", "title": "Dry run: nothing was deleted", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.delete.dry_run/", "needs_review": false}
-->

A delete with --dry-run: it says what it would delete and deletes nothing.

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
| info | pass | `Dry run: nothing was deleted` | `Would delete <path>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool honors --dry-run. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-backup restore asks for confirmation before it writes, and `--dry-run` writes nothing.

## Related findings

- [`backup.delete.complete`](backup.delete.complete.md)
