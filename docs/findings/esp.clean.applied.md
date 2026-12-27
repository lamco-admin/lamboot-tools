# esp.clean.applied

<!-- finding-meta
{"id": "esp.clean.applied", "kind": "finding", "title": "<removed> file(s) removed, <failures> failure(s)", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_clean", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.clean.applied/", "needs_review": false}
-->

The cleanup ran with --apply and reports how many files it removed and how many removals failed.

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
| info | pass | `<removed> file(s) removed, <failures> failure(s)` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

After the confirmation (`--yes` or the typed word), the tool removes each stale file and counts failures. The finding is info, and a failure makes the run exit with code 2.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

`lamboot-esp clean --apply` never removes boot loaders, UKIs, BLS entries or the files under EFI/BOOT, and it takes a backup of the ESP first.

## Related findings

- [`esp.clean.preview`](esp.clean.preview.md)
- [`esp.clean.remount_failed`](esp.clean.remount_failed.md)
