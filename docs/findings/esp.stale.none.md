# esp.stale.none

<!-- finding-meta
{"id": "esp.stale.none", "kind": "finding", "title": "No stale files detected", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_stale", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.stale.none/", "needs_review": false}
-->

No stale files were found on the ESP.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_stale`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `No stale files detected` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool found none of the stale kinds it looks for. Always info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.clean.no_stale`](esp.clean.no_stale.md)
