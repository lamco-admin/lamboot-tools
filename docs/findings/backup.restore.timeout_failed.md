# backup.restore.timeout_failed

<!-- finding-meta
{"id": "backup.restore.timeout_failed", "kind": "finding", "title": "efibootmgr refused the timeout <SN_TIMEOUT>", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["warning"], "statuses": ["warn"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.restore.timeout_failed/", "needs_review": false}
-->

efibootmgr refused the boot menu timeout the restore tried to set.

## Facts

- Tool: `lamboot-backup`
- Category: `backup`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-backup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `efibootmgr refused the timeout <SN_TIMEOUT>` | `<value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool ran efibootmgr --timeout and it failed. Warning: the rest of the restore went on.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-backup restore asks for confirmation before it writes, and `--dry-run` writes nothing.

## Related findings

- [`backup.restore.order_failed`](backup.restore.order_failed.md)
