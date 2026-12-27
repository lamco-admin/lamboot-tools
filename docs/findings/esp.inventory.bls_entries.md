# esp.inventory.bls_entries

<!-- finding-meta
{"id": "esp.inventory.bls_entries", "kind": "finding", "title": "<bls_count> BLS entry/entries", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_inventory", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.inventory.bls_entries/", "needs_review": false}
-->

How many BLS entries are on the ESP under loader/entries.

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
| info | pass | `<bls_count> BLS entry/entries` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool counts the .conf files there. The finding appears only when the count is above zero. Always info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`bls.count`](bls.count.md)
