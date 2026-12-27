# repair.nvram.entry_count

<!-- finding-meta
{"id": "repair.nvram.entry_count", "kind": "finding", "title": "<entry_count> Boot#### entries in NVRAM", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_nvram", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.nvram.entry_count/", "needs_review": false}
-->

How many Boot#### entries NVRAM holds.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_nvram`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `<entry_count> Boot#### entries in NVRAM` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool counts the entries. Always info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`boot_entries.count`](boot_entries.count.md)
- [`repair.nvram.no_entries`](repair.nvram.no_entries.md)
