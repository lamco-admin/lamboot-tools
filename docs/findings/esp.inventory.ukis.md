# esp.inventory.ukis

<!-- finding-meta
{"id": "esp.inventory.ukis", "kind": "finding", "title": "<uki_count> UKI(s) in EFI/Linux/", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_inventory", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.inventory.ukis/", "needs_review": false}
-->

How many unified kernel images are in EFI/Linux on the ESP.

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
| info | pass | `<uki_count> UKI(s) in EFI/Linux/` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool counts the .efi files there. The finding appears only when the count is above zero. Always info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`kernel.uki.count`](kernel.uki.count.md)
