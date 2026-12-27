# backup.restore.dry_run

<!-- finding-meta
{"id": "backup.restore.dry_run", "kind": "finding", "title": "Dry run: nothing was changed", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.restore.dry_run/", "needs_review": false}
-->

A restore with --dry-run: it says what a real run would change and changes nothing.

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
| info | pass | `Dry run: nothing was changed` | `A real run would save the ESP as it is now, then restore it from <ESPSRC_DIR>.` |
| info | pass | `Dry run: nothing was changed` | `A real run would save the current state first, then: <would>` |
| info | pass | `Dry run: nothing was changed` | `A real run would back up <OPT_VARS_FILE>, then set the boot order to <PL_EFFECTIVE>, the timeout to <SN_TIMEOUT> and recreate <PL_CREATE> entries.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool computes the plan (boot order, timeout, entries to recreate, ESP files) and prints it. Info.

## What to do

```console
$ lamboot-backup restore LABEL --dry-run
$ sudo lamboot-backup restore LABEL
```

Look at the plan, then run it for real with the same arguments and without --dry-run:

## What the tool won't do for you

lamboot-backup restore asks for confirmation before it writes, and `--dry-run` writes nothing.

## Related findings

- [`backup.restore.complete`](backup.restore.complete.md)
