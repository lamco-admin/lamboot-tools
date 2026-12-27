# esp.stale.macos_remnants

<!-- finding-meta
{"id": "esp.stale.macos_remnants", "kind": "finding", "title": "<macos> macOS remnant(s) on the ESP (mach_kernel, System/)", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_stale", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.stale.macos_remnants/", "needs_review": false}
-->

A mach_kernel file or a System directory at the top of the ESP, left by macOS recovery media or a past dual boot.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_stale`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `<macos> macOS remnant(s) on the ESP (mach_kernel, System/)` | `Left by macOS recovery media or dual-boot history.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool looks for those two names at the ESP's top level, ignoring case. Any hit is a warning with the count.

## What to do

The tool's suggestion: `Preview removal.`

```console
$ sudo lamboot-esp clean
```

Also useful:

```console
$ lamboot-esp clean --apply
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.stale.backup_files`](esp.stale.backup_files.md)
