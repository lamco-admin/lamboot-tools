# esp.clean.category_skipped

<!-- finding-meta
{"id": "esp.clean.category_skipped", "kind": "finding", "title": "A clean category couldn't run", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_clean", "severities": ["info"], "statuses": ["skip"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.clean.category_skipped/", "needs_review": false}
-->

A clean category you asked for couldn't run here, so it listed nothing.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_clean`
- Severities it can have: info
- Statuses it can have: skip
- Emitted from: `tools/lamboot-esp`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `A clean category couldn't run` | `<note>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

orphan-vendor-dirs and duplicate-loaders compare the ESP with the firmware's boot entries. Offline, on a machine that didn't boot UEFI, or without efibootmgr, the tool can't read those entries and says so instead of guessing. The finding is info.

## What to do

```console
$ sudo lamboot-esp clean --category orphan-vendor-dirs
```

Run the category on the running system, where the boot entries can be read:

## What the tool won't do for you

Without the boot entries the tool never decides that a directory or a loader copy is unused.

## Related findings

- [`esp.clean.preview`](esp.clean.preview.md)
- [`esp.clean.no_stale`](esp.clean.no_stale.md)
