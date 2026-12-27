# esp.deploy.dry_run

<!-- finding-meta
{"id": "esp.deploy.dry_run", "kind": "finding", "title": "Dry run: <would> file(s) would change, <current> already current", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_deploy", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.deploy.dry_run/", "needs_review": false}
-->

A deploy with --dry-run: it reports how many files would change and writes nothing.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_deploy`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-esp`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Dry run: <would> file(s) would change, <current> already current` | `Nothing was written, mounted or removed.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool compares each file with what's on the ESP. Always info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

`lamboot-esp clean` removes nothing without `--apply`; it then asks for a confirmation that `--yes` answers, and it never removes a boot loader, UKI or BLS entry that something still uses.

## Related findings

- [`esp.deploy.complete`](esp.deploy.complete.md)
