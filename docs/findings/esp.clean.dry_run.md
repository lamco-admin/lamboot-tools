# esp.clean.dry_run

<!-- finding-meta
{"id": "esp.clean.dry_run", "kind": "finding", "title": "Dry run: <count> file(s) would be removed", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_clean", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.clean.dry_run/", "needs_review": false}
-->

A cleanup run with --dry-run: it printed what it would remove and removed nothing.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_clean`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-esp`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Dry run: <count> file(s) would be removed` | `Nothing was removed.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool honors the global --dry-run flag even when --apply is also given. Always info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

`lamboot-esp clean` removes nothing without `--apply`; it then asks for a confirmation that `--yes` answers, and it never removes a boot loader, UKI or BLS entry that something still uses.

## Related findings

- [`esp.clean.preview`](esp.clean.preview.md)
- [`esp.clean.applied`](esp.clean.applied.md)
