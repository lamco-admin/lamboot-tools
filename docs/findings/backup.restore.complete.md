# backup.restore.complete

<!-- finding-meta
{"id": "backup.restore.complete", "kind": "finding", "title": "Restored the boot configuration from the snapshot", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.restore.complete/", "needs_review": false}
-->

The restore finished: the boot configuration is back to the snapshot's, and the state before the restore is saved as pre-restore-RUNID.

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
| info | pass | `Restored the boot configuration from the snapshot` | `Boot order <PL_EFFECTIVE>, timeout <SN_TIMEOUT>, <PL_CREATE> entries recreated. The previous state: pre-restore-<LAMBOOT_RUN_ID>.` |
| info | pass | `Restored the boot configuration into the variable store` | `Boot order <final>, timeout <SN_TIMEOUT>. The original file is saved in <LAMBOOT_BACKUP_REF>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

After writing the boot order and timeout and recreating entries, the tool reads the firmware (or the variable store) back and compares. Info.

## What to do

```console
$ lamboot-backup list
```

## What the tool won't do for you

lamboot-backup restore asks for confirmation before it writes, and `--dry-run` writes nothing.

## Related findings

- [`backup.restore.verify_failed`](backup.restore.verify_failed.md)
- [`backup.restore.order_failed`](backup.restore.order_failed.md)
- [`backup.save.complete`](backup.save.complete.md)
