# esp.clean.no_stale

<!-- finding-meta
{"id": "esp.clean.no_stale", "kind": "finding", "title": "No stale files to remove", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_clean", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.clean.no_stale/", "needs_review": false}
-->

The cleanup found nothing to remove.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_clean`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `No stale files to remove` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

After scanning, the stale count is zero. Always info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

`lamboot-esp clean` removes nothing without `--apply`; it then asks for a confirmation that `--yes` answers, and it never removes a boot loader, UKI or BLS entry that something still uses.

## Related findings

- [`esp.stale.none`](esp.stale.none.md)
