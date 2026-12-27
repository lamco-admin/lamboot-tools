# backup.save.dry_run

<!-- finding-meta
{"id": "backup.save.dry_run", "kind": "finding", "title": "Dry run: nothing was saved", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.save.dry_run/", "needs_review": false}
-->

A save with --dry-run: it says what it would save and writes nothing.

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
| info | pass | `Dry run: nothing was saved` | `Would save the ESP files of <OPT_ESP_PATH>.` |
| info | pass | `Dry run: would save <entries> boot entries to <target>` | `Nothing was written.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool honors the global --dry-run flag. Info.

## What to do

```console
$ sudo lamboot-backup save LABEL
```

Save for real by running the same command without --dry-run:

## What the tool won't do for you

lamboot-backup restore asks for confirmation before it writes, and `--dry-run` writes nothing.

## Related findings

- [`backup.save.complete`](backup.save.complete.md)
