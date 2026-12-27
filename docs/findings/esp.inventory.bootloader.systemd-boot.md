# esp.inventory.bootloader.systemd-boot

<!-- finding-meta
{"id": "esp.inventory.bootloader.systemd-boot", "kind": "instance", "title": "<name><distro>)}: <value> (<size_kb> KiB)", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_inventory", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.inventory.bootloader.systemd-boot/", "needs_review": false, "family": "esp.inventory.bootloader.NAME"}
-->

`esp.inventory.bootloader.systemd-boot` is one id of the family `esp.inventory.bootloader.NAME`, where `NAME` is the bootloader's short name. Here it's `systemd-boot`.

One bootloader the inventory found on the ESP, with its size and the distribution directory it sits in.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_inventory`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `<name><distro>)}: <value> (<size_kb> KiB)` | `Located at <path>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool checks fixed paths for systemd-boot, GRUB, shim, rEFInd, LamBoot and the Windows Boot Manager. Each file found gets an info finding.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.inventory.bootloader.NAME`](esp.inventory.bootloader.NAME.md)
- [`esp.inventory.bootloaders`](esp.inventory.bootloaders.md)
- [`bootloader.NAME.present`](bootloader.NAME.present.md)
