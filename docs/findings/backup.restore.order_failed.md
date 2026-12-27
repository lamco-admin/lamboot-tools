# backup.restore.order_failed

<!-- finding-meta
{"id": "backup.restore.order_failed", "kind": "finding", "title": "efibootmgr refused the boot order <PL_EFFECTIVE>", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.restore.order_failed/", "needs_review": false}
-->

efibootmgr refused the boot order the restore tried to set.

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
| error | fail | `efibootmgr refused the boot order <PL_EFFECTIVE>` | `<value>. The current state is saved as pre-restore-<LAMBOOT_RUN_ID>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool ran efibootmgr --bootorder and it failed. Error. The state before the restore is saved as pre-restore-RUNID.

## What to do

```console
$ lamboot-backup list
```

## What the tool won't do for you

lamboot-backup restore asks for confirmation before it writes, and `--dry-run` writes nothing.

## Related findings

- [`backup.restore.verify_failed`](backup.restore.verify_failed.md)
