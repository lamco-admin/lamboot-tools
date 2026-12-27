# backup.restore.esp_failed

<!-- finding-meta
{"id": "backup.restore.esp_failed", "kind": "finding", "title": "The ESP restore failed (code <rc>)", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.restore.esp_failed/", "needs_review": false}
-->

The ESP restore stopped with an error. Some files may have been written; the ESP as it was is saved.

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
| error | fail | `The ESP restore failed (code <rc>)` | `Written before it stopped: <ESP_SNAPSHOT_RESTORED>. The ESP as it was is saved in <pre>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool's ESP restore returned a non-zero code. Error, with the count it wrote before it stopped and where the pre-restore copy is.

## What to do

```console
$ lamboot-backup list
```

Restore the saved copy of the ESP, then find what stopped the first run:

## What the tool won't do for you

lamboot-backup restore asks for confirmation before it writes, and `--dry-run` writes nothing.

## Related findings

- [`backup.restore.esp_complete`](backup.restore.esp_complete.md)
