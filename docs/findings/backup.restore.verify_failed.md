# backup.restore.verify_failed

<!-- finding-meta
{"id": "backup.restore.verify_failed", "kind": "finding", "title": "The firmware doesn't hold what was written", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.restore.verify_failed/", "needs_review": false}
-->

After the restore, the firmware (or the variable store) doesn't hold what was written.

## Facts

- Tool: `lamboot-backup`
- Category: `backup`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-backup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `The firmware doesn't hold what was written` | `<wrong>. The previous state is saved as pre-restore-<LAMBOOT_RUN_ID>.` |
| error | fail | `The variable store doesn't hold what was written` | `The boot order reads <NV_ORDER>, expected <final>. The original is in <LAMBOOT_BACKUP_REF>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool read the boot order back and compared. A difference is an error, and the saved pre-restore state is named.

## What to do

```console
$ lamboot-backup list
```

Restore the saved state, or run the restore again:

## What the tool won't do for you

lamboot-backup restore asks for confirmation before it writes, and `--dry-run` writes nothing.

## Related findings

- [`backup.restore.order_failed`](backup.restore.order_failed.md)
- [`backup.restore.complete`](backup.restore.complete.md)
