# esp.inventory.identity

<!-- finding-meta
{"id": "esp.inventory.identity", "kind": "finding", "title": "ESP device: <ESP_DEV>", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_inventory", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.inventory.identity/", "needs_review": false}
-->

Names the ESP's device and its filesystem UUID.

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
| info | pass | `ESP device: <ESP_DEV>` | `Filesystem UUID: <part_uuid>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool reads the device from the mount and the UUID with blkid. Always info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.inventory.totals`](esp.inventory.totals.md)
