# esp.mount.not_found

<!-- finding-meta
{"id": "esp.mount.not_found", "kind": "finding", "title": "No ESP partition found", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_mount", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.mount.not_found/", "needs_review": false}
-->

No partition on any disk has the ESP type GUID, so there is nothing to mount.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_mount`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-esp`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `No ESP partition found` | `No partition on any disk has the ESP type GUID, so there is nothing to mount.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool lists the partitions and their type GUIDs with lsblk. If none is c12a7328-f81f-11d2-ba4b-00a0c93ec93b the finding is an error.

## What to do

```console
$ lamboot-migrate to-uefi --dry-run
```

Creating an ESP is part of a UEFI migration. Read the plan first:

## What the tool won't do for you

`lamboot-esp clean` removes nothing without `--apply`; it then asks for a confirmation that `--yes` answers, and it never removes a boot loader, UKI or BLS entry that something still uses.

## Related findings

- [`esp.not_found`](esp.not_found.md)
- [`repair.esp.not_found`](repair.esp.not_found.md)
