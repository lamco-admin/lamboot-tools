# esp.mount.already

<!-- finding-meta
{"id": "esp.mount.already", "kind": "finding", "title": "The ESP is already mounted", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_mount", "severities": ["info"], "statuses": ["skip"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.mount.already/", "needs_review": false}
-->

The ESP, or something else, is already mounted where `lamboot-esp mount` was asked to mount it, so it did nothing.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_mount`
- Severities it can have: info
- Statuses it can have: skip
- Emitted from: `tools/lamboot-esp`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `The ESP is already mounted` | `It is mounted at <mp>; nothing was changed.` |
| info | skip | `The ESP is already mounted` | `<mp> is a mount point already; nothing was changed.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool looks for a mounted ESP, or for a mount at the --esp mount point. A hit is info and the exit code is 3.

## What to do

Nothing needs fixing.

## What the tool won't do for you

`lamboot-esp clean` removes nothing without `--apply`; it then asks for a confirmation that `--yes` answers, and it never removes a boot loader, UKI or BLS entry that something still uses.

## Related findings

- [`esp.mount.done`](esp.mount.done.md)
- [`esp.mounted`](esp.mounted.md)
