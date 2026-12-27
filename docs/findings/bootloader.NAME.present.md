# bootloader.NAME.present

<!-- finding-meta
{"id": "bootloader.NAME.present", "kind": "family", "title": "<name> present on ESP", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "bootloader", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/bootloader.NAME.present/", "needs_review": false, "pattern": "bootloader.<name>.present", "placeholder": "NAME", "instances": 6}
-->

This page covers a family of ids. In `bootloader.NAME.present`, `NAME` is the bootloader's short name, for example grub, systemd-boot or lamboot.

Values the code knows today: `grub`, `lamboot`, `limine`, `refind`, `systemd-boot`, `windows`.

One known bootloader's binary is on the ESP.

## Facts

- Tool: `lamboot-diagnose`
- Category: `bootloader`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `<name> present on ESP` | `<path> (<size_kb> KiB)` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan looks for each known bootloader's file under EFI/. For each one found it emits an info finding with the path and size.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`bootloader.count`](bootloader.count.md)
- [`bootloader.NAME.pe_format`](bootloader.NAME.pe_format.md)
- [`esp.inventory.bootloader.NAME`](esp.inventory.bootloader.NAME.md)
