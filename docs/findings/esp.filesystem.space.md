# esp.filesystem.space

<!-- finding-meta
{"id": "esp.filesystem.space", "kind": "finding", "title": "ESP critically low on space", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_filesystem", "severities": ["error", "warning", "info"], "statuses": ["fail", "pass", "warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.filesystem.space/", "needs_review": false}
-->

The ESP is low on free space. A kernel or bootloader update that can't write its files can leave the system unbootable.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_filesystem`
- Severities it can have: error, warning, info
- Statuses it can have: fail, pass, warn
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `ESP critically low on space` | `Only <avail_mb> MB free of <total_mb> MB (<free_pct>% free).` |
| warning | warn | `ESP low on space` | `<avail_mb> MB free of <total_mb> MB (<free_pct>% free).` |
| info | pass | `ESP has <free_pct>% free (<avail_mb>/<total_mb> MB)` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool reads free and total space of the ESP with df. 10 percent free or more is info, below 10 percent is a warning, and below 5 percent is an error.

## What to do

The tool's suggestions, by case:

- `Remove stale files.`
- `Preview stale files to remove.`

```console
$ sudo lamboot-esp clean --apply
$ sudo lamboot-esp clean
```

Read the dry-run list, then apply it:

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.free_space`](esp.free_space.md)
- [`esp.stale.backup_files`](esp.stale.backup_files.md)
- [`esp.stale.interrupted_tmp`](esp.stale.interrupted_tmp.md)
- [`esp.stale.macos_remnants`](esp.stale.macos_remnants.md)
- [`esp.clean.preview`](esp.clean.preview.md)
