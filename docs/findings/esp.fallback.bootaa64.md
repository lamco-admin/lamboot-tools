# esp.fallback.bootaa64

<!-- finding-meta
{"id": "esp.fallback.bootaa64", "kind": "finding", "title": "aarch64 fallback loader present", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_fallback", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.fallback.bootaa64/", "needs_review": false}
-->

Notes that the aarch64 fallback loader, EFI/BOOT/BOOTAA64.EFI, is present.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_fallback`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `aarch64 fallback loader present` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool emits this info finding when it finds the file. When it's absent the tool says nothing, because an x86_64 machine doesn't need it.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.fallback.bootx64`](esp.fallback.bootx64.md)
