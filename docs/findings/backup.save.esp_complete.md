# backup.save.esp_complete

<!-- finding-meta
{"id": "backup.save.esp_complete", "kind": "finding", "title": "Saved <ESP_SAVED_FILES> ESP files (<ESP_SAVED_BYTES> bytes) in <dir>", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.save.esp_complete/", "needs_review": false}
-->

The save also copied the ESP's files (and, with the right option, the raw partition image).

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
| info | pass | `Saved <ESP_SAVED_FILES> ESP files (<ESP_SAVED_BYTES> bytes) in <dir>` | `<note>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

With --include-esp the tool copies every file on the ESP into the snapshot with a manifest of checksums, then reads each back against its source. Info.

## What to do

```console
$ lamboot-backup save --include-esp
```

## What the tool won't do for you

lamboot-backup restore asks for confirmation before it writes, and `--dry-run` writes nothing.

## Related findings

- [`backup.restore.esp_complete`](backup.restore.esp_complete.md)
