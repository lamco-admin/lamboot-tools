# backup.save.complete

<!-- finding-meta
{"id": "backup.save.complete", "kind": "finding", "title": "Saved <entries> boot entries to <target>", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.save.complete/", "needs_review": false}
-->

`lamboot-backup save` wrote a snapshot of the boot entries, boot order and timeout, and says where.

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
| info | pass | `Saved <entries> boot entries to <target>` | `Boot order: <NV_ORDER>. Secure Boot: <sb>. Restore it with: lamboot-backup restore <label>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool read the firmware's Boot#### entries, BootOrder, timeout and Secure Boot state with efibootmgr, wrote them to the target file or to the backup store, and read the result back. Info.

## What to do

```console
$ lamboot-backup list
$ lamboot-backup verify
```

## What the tool won't do for you

lamboot-backup restore asks for confirmation before it writes, and `--dry-run` writes nothing.

## Related findings

- [`backup.save.dry_run`](backup.save.dry_run.md)
- [`backup.save.esp_complete`](backup.save.esp_complete.md)
- [`backup.restore.complete`](backup.restore.complete.md)
