# backup.restore.missing_entries

<!-- finding-meta
{"id": "backup.restore.missing_entries", "kind": "finding", "title": "<PL_MISSING> boot entries from the snapshot are not in the firmware", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.restore.missing_entries/", "needs_review": false}
-->

Boot entries in the snapshot aren't in the firmware, so the restore leaves them missing unless you ask it to recreate them.

## Facts

- Tool: `lamboot-backup`
- Category: `backup`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-backup`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `<PL_MISSING> boot entries from the snapshot are not in the firmware` | `<value>` |
| warning | warn | `<PL_MISSING> boot entries from the snapshot would stay missing` | `<value>` |
| warning | warn | `<PL_MISSING> boot entries from the snapshot are not in the variable store` | `<value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool compares the snapshot's entry numbers with the firmware's. Any entry that's absent is a warning that lists them.

## What to do

The tool's suggestions, by case:

- `Recreate them from the snapshot where it can be done.`
- `Recreate them where it can be done.`

```console
$ sudo lamboot-backup restore <arg> --include-entries
```

Also useful:

```console
$ lamboot-backup restore --include-entries
```

## What the tool won't do for you

lamboot-backup restore asks for confirmation before it writes, and `--dry-run` writes nothing.

## Related findings

- [`backup.restore.entry_recreated`](backup.restore.entry_recreated.md)
- [`backup.restore.empty_order`](backup.restore.empty_order.md)
