# repair.fstab.missing_esp

<!-- finding-meta
{"id": "repair.fstab.missing_esp", "kind": "finding", "title": "ESP entry missing from /etc/fstab", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_fstab", "severities": ["warning"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.fstab.missing_esp/", "needs_review": false}
-->

/etc/fstab has no line for the ESP, so it won't be mounted after a reboot.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_fstab`
- Severities it can have: warning
- Statuses it can have: fail
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | fail | `ESP entry missing from /etc/fstab` | `<ESP_MOUNT> will not mount automatically on boot.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool reads fstab, looks for the ESP's mount point and reads the ESP's UUID. If there's no entry and the UUID is known, it plans a step that appends a UUID= line.

## What to do

The tool's suggestion: `Add ESP entry to fstab.`

```console
$ sudo lamboot-repair --fix-fstab --auto
```

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`fstab.esp_entry`](fstab.esp_entry.md)
- [`esp.fstab.present`](esp.fstab.present.md)
