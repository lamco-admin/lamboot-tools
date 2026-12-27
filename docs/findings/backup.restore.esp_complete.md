# backup.restore.esp_complete

<!-- finding-meta
{"id": "backup.restore.esp_complete", "kind": "finding", "title": "Restored the ESP: <ESP_SNAPSHOT_RESTORED> file(s) written, <ESP_SNAPSHOT_UNCHANGED> already matched", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.restore.esp_complete/", "needs_review": false}
-->

The ESP restore wrote the files from the snapshot and read them back against its manifest.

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
| info | pass | `Restored the ESP: <ESP_SNAPSHOT_RESTORED> file(s) written, <ESP_SNAPSHOT_UNCHANGED> already matched` | `Read back against the manifest. Not in the snapshot: <ESP_SNAPSHOT_EXTRA> file(s) <value>. The ESP as it was: <pre>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool wrote each snapshot file to the ESP, skipped files that already matched and compared the result with the manifest. Info. The ESP as it was before is saved too.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-backup restore asks for confirmation before it writes, and `--dry-run` writes nothing.

## Related findings

- [`backup.restore.esp_failed`](backup.restore.esp_failed.md)
- [`backup.save.esp_complete`](backup.save.esp_complete.md)
