# esp.fstab.uuid_form

<!-- finding-meta
{"id": "esp.fstab.uuid_form", "kind": "finding", "title": "ESP fstab entry uses device path", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_fstab", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.fstab.uuid_form/", "needs_review": false}
-->

The ESP's fstab line uses a device path such as /dev/sda1, which can change when disks are added or reordered.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_fstab`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `ESP fstab entry uses device path` | `Device paths may change; use UUID= form for stability.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool reads the first field of the ESP's line and warns when it starts with /dev/.

## What to do

The tool's suggestion: `Rewrite ESP entry to UUID form.`

```console
$ sudo lamboot-repair --fix-fstab
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`fstab.esp_uuid_form`](fstab.esp_uuid_form.md)
- [`esp.fstab.present`](esp.fstab.present.md)
