# fstab.esp_uuid_form

<!-- finding-meta
{"id": "fstab.esp_uuid_form", "kind": "finding", "title": "ESP fstab entry uses device path", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "fstab", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": ["moderate"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/fstab.esp_uuid_form/", "needs_review": false}
-->

The ESP's fstab line uses a device path such as /dev/sda1. Device names change when disks are added or reordered.

## Facts

- Tool: `lamboot-diagnose`
- Category: `fstab`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `ESP fstab entry uses device path` | `Device paths may change after partition reshape; use UUID= instead.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads the first field of the ESP's fstab line. It's a warning when it starts with /dev/ and isn't a stable name.

## What to do

The tool's suggestion: `Rewrite ESP entry to UUID form.`

```console
$ sudo lamboot-repair --fix-fstab
```

Risk the tool assigns to the fix: moderate.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`fstab.esp_entry`](fstab.esp_entry.md)
- [`fstab.dev_paths`](fstab.dev_paths.md)
- [`esp.fstab.uuid_form`](esp.fstab.uuid_form.md)
