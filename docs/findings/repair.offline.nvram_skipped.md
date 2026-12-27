# repair.offline.nvram_skipped

<!-- finding-meta
{"id": "repair.offline.nvram_skipped", "kind": "finding", "title": "NVRAM not inspected (no --nvram FILE provided)", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_nvram", "severities": ["info"], "statuses": ["skip"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.offline.nvram_skipped/", "needs_review": false}
-->

An offline repair ran without --nvram, so the firmware variables weren't inspected.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_nvram`
- Severities it can have: info
- Statuses it can have: skip
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `NVRAM not inspected (no --nvram FILE provided)` | `Pass --nvram /path/to/OVMF_VARS.fd to inspect or repair Boot entries.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

When --nvram isn't given, the tool skips the variable store and says so. Always an info skip.

## What to do

```console
$ lamboot-repair --offline /dev/DISK --nvram VARS.fd --plan-only
```

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`repair.offline.nvram_missing`](repair.offline.nvram_missing.md)
- [`repair.offline.nvram_device`](repair.offline.nvram_device.md)
