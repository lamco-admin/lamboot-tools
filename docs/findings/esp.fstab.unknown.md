# esp.fstab.unknown

<!-- finding-meta
{"id": "esp.fstab.unknown", "kind": "finding", "title": "ESP fstab entry form unrecognized", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_fstab", "severities": ["warning"], "statuses": ["skip"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.fstab.unknown/", "needs_review": false}
-->

The ESP's mount point is in fstab, but the first field has a form the tool doesn't recognize.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_fstab`
- Severities it can have: warning
- Statuses it can have: skip
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | skip | `ESP fstab entry form unrecognized` | `Found <ESP_MOUNT> in <fstab> but could not classify its mount spec.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool finds the line for the ESP mount point and tries to classify its first field as UUID=, PARTUUID=, LABEL= or a device path. If none fits, it reports a warning skip, and only when no other fstab finding was reported.

## What to do

The tool's suggestion: `Inspect fstab manually.`

```console
$ grep <ESP_MOUNT> <fstab>
```

Read the line yourself and decide whether it names the ESP in a way that survives a disk reorder.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.fstab.present`](esp.fstab.present.md)
