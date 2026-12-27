# esp.fstab.present

<!-- finding-meta
{"id": "esp.fstab.present", "kind": "finding", "title": "fstab check skipped (no rootfs detected on offline disk)", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_fstab", "severities": ["warning", "info"], "statuses": ["fail", "pass", "skip"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.fstab.present/", "needs_review": false}
-->

Checks that /etc/fstab mounts the ESP.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_fstab`
- Severities it can have: warning, info
- Statuses it can have: fail, pass, skip
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | skip | `fstab not readable at <fstab>` |  |
| warning | fail | `ESP not in fstab` | `<mount_label> will not mount automatically on boot.` |
| info | skip | `fstab check skipped (no rootfs detected on offline disk)` |  |
| info | pass | `ESP in fstab with UUID` |  |
| info | pass | `ESP in fstab` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool reads fstab of the system (of the offline root when you pass --offline) and looks for the ESP's mount point. No entry is a warning and a fail. An entry that uses UUID= is info, and so is any other recognized form. An unreadable fstab, or an offline disk with no root filesystem, is a skip.

## What to do

The tool's suggestion: `Add ESP entry to fstab.`

```console
$ sudo lamboot-repair --fix-fstab
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`fstab.esp_entry`](fstab.esp_entry.md)
- [`esp.fstab.uuid_form`](esp.fstab.uuid_form.md)
- [`esp.fstab.unknown`](esp.fstab.unknown.md)
- [`repair.fstab.missing_esp`](repair.fstab.missing_esp.md)
