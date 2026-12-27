# backup.restore.esp_image

<!-- finding-meta
{"id": "backup.restore.esp_image", "kind": "finding", "title": "Restored the raw ESP image onto <OPT_ESP_DEVICE>", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "category": "backup", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/backup.restore.esp_image/", "needs_review": false}
-->

The restore wrote a raw ESP partition image onto the device and read it back.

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
| info | pass | `Restored the raw ESP image onto <OPT_ESP_DEVICE>` | `Read back and compared.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

With --esp-device and a snapshot that has a raw image, the tool wrote the image and compared the bytes. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

`--dry-run` writes nothing, and the restore reads the image back and compares it after it writes.

## Related findings

- [`backup.restore.esp_complete`](backup.restore.esp_complete.md)
