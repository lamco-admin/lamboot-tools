# backup.restore.noop

<!-- finding-meta
{"id": "backup.restore.noop", "kind": "finding", "title": "The current NVRAM already matches the snapshot", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.restore.noop/", "needs_review": false}
-->

The current NVRAM already matches the snapshot, so the restore changed nothing.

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
| info | pass | `The current NVRAM already matches the snapshot` | `Boot order and timeout are unchanged.` |
| info | pass | `The variable store already matches the snapshot` | `Boot order and timeout are unchanged.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool compared boot order and timeout with the snapshot and found them equal. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-backup restore asks for confirmation before it writes, and `--dry-run` writes nothing.

## Related findings

- [`backup.restore.nothing_to_change`](backup.restore.nothing_to_change.md)
