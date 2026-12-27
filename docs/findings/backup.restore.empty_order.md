# backup.restore.empty_order

<!-- finding-meta
{"id": "backup.restore.empty_order", "kind": "finding", "title": "Restore refused: it would leave the boot order empty", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.restore.empty_order/", "needs_review": false}
-->

The restore would leave BootOrder empty, so it refused. None of the saved order's entries exists, and none can be recreated.

## Facts

- Tool: `lamboot-backup`
- Category: `backup`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-backup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `Restore refused: it would leave the boot order empty` | `None of the entries in the saved order (<SN_ORDER>) exists and none can be recreated, so BootOrder would be empty and the machine might not boot. Nothing was changed. <value>` |
| critical | fail | `Restore refused: it would leave the boot order empty` | `None of the entries in the saved order (<SN_ORDER>) exists in <OPT_VARS_FILE> and none can be recreated. Nothing was changed. <value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool computes the effective boot order after the restore. An empty result is critical, and nothing is changed. No flag overrides it.

## What to do

The tool's suggestion: `Recreate the entries first, or restore a different snapshot.`

```console
$ lamboot-backup list
```

Recreate the entries first, or restore a different snapshot:

## What the tool won't do for you

The restore stops before it writes anything. `--force` and `--yes` answer the confirmation, not this check, so neither lets an empty BootOrder through.

## Related findings

- [`backup.restore.missing_entries`](backup.restore.missing_entries.md)
