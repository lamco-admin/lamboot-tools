# esp.inventory.bootloaders

<!-- finding-meta
{"id": "esp.inventory.bootloaders", "kind": "finding", "title": "<bl_count> bootloader(s) detected", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_inventory", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.inventory.bootloaders/", "needs_review": false}
-->

How many bootloaders the inventory found on the ESP. Each one has its own esp.inventory.bootloader.NAME finding.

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
| info | pass | `<bl_count> bootloader(s) detected` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool counts the bootloader binaries it recognizes. Always info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.inventory.bootloader.NAME`](esp.inventory.bootloader.NAME.md)
- [`bootloader.count`](bootloader.count.md)
