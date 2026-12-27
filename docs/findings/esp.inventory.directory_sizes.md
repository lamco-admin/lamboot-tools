# esp.inventory.directory_sizes

<!-- finding-meta
{"id": "esp.inventory.directory_sizes", "kind": "finding", "title": "Top-level EFI/ subdirectories enumerated", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_inventory", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.inventory.directory_sizes/", "needs_review": false}
-->

The size of each top-level directory under EFI/, so you can see what fills the ESP.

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
| info | pass | `Top-level EFI/ subdirectories enumerated` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool measures each directory with du. Always info; the sizes are in the finding's context.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.filesystem.space`](esp.filesystem.space.md)
