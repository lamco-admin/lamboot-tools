# backup.restore.nothing_to_change

<!-- finding-meta
{"id": "backup.restore.nothing_to_change", "kind": "finding", "title": "The boot order and timeout already match the snapshot", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.restore.nothing_to_change/", "needs_review": false}
-->

The boot order and timeout already match the snapshot. Only entries that are missing differ.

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
| info | pass | `The boot order and timeout already match the snapshot` | `Only the missing entries differ.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool compared them and found them equal. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-backup restore asks for confirmation before it writes, and `--dry-run` writes nothing.

## Related findings

- [`backup.restore.missing_entries`](backup.restore.missing_entries.md)
