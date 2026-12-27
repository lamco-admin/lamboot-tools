# boot_entries.bootorder

<!-- finding-meta
{"id": "boot_entries.bootorder", "kind": "finding", "title": "BootOrder set", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "boot_entries", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "command", "risks": ["safe"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/boot_entries.bootorder/", "needs_review": false}
-->

Says whether the firmware has a BootOrder variable. Without one the firmware picks its own order.

## Facts

- Tool: `lamboot-diagnose`
- Category: `boot_entries`
- Severities it can have: warning, info
- Statuses it can have: pass, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `BootOrder not set` | `The image has no BootOrder, so the firmware falls back to removable-media boot or its default.` |
| warning | warn | `BootOrder not set` | `Firmware will fall back to removable-media boot or its default.` |
| info | pass | `BootOrder set` | `First entry: Boot<first>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads the BootOrder line of efibootmgr's output. A value is info; no value is a warning.

## What to do

The tool's suggestion: `Set BootOrder from the boot entries there are.`

```console
$ sudo lamboot-repair
```

Risk the tool assigns to the fix: safe.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`repair.nvram.bootorder_unset`](repair.nvram.bootorder_unset.md)
- [`repair.nvram.lamboot_not_first`](repair.nvram.lamboot_not_first.md)
