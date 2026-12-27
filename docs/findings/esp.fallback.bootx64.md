# esp.fallback.bootx64

<!-- finding-meta
{"id": "esp.fallback.bootx64", "kind": "finding", "title": "x86_64 fallback loader present", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_fallback", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.fallback.bootx64/", "needs_review": false}
-->

Checks that EFI/BOOT/BOOTX64.EFI exists. The firmware boots it when no NVRAM entry works, and removable media use it.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_fallback`
- Severities it can have: warning, info
- Statuses it can have: pass, warn
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Fallback loader EFI/BOOT/BOOTX64.EFI missing` | `Firmware will not boot from removable media without an explicit NVRAM entry.` |
| info | pass | `x86_64 fallback loader present` | `<actual> (<size_kb> KiB)` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool looks for the file with either capitalization. Present is info. Missing is a warning. The check doesn't judge what the file is; lamboot-diagnose does that as esp.fallback_path.

## What to do

The tool's suggestion: `Populate fallback via bootloader reinstall.`

```console
$ sudo lamboot-repair
```

Also useful:

```console
$ lamboot-repair --plan-only
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.fallback_path`](esp.fallback_path.md)
- [`esp.fallback.bootaa64`](esp.fallback.bootaa64.md)
- [`repair.fallback.missing`](repair.fallback.missing.md)
