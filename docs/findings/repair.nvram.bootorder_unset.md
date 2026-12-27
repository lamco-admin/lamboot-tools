# repair.nvram.bootorder_unset

<!-- finding-meta
{"id": "repair.nvram.bootorder_unset", "kind": "finding", "title": "BootOrder variable not set", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_nvram", "severities": ["warning"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.nvram.bootorder_unset/", "needs_review": false}
-->

The firmware has boot entries but no BootOrder variable, so it picks its own order.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_nvram`
- Severities it can have: warning
- Statuses it can have: fail
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | fail | `BootOrder variable not set` | `Discovered entries: <discovered>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool reads BootOrder and the list of entries it discovered. Entries and no BootOrder is a warning, and the plan sets BootOrder from the discovered entries.

## What to do

The tool's suggestion: `Set BootOrder.`

```console
$ sudo lamboot-repair --auto
```

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`boot_entries.bootorder`](boot_entries.bootorder.md)
- [`repair.nvram.lamboot_not_first`](repair.nvram.lamboot_not_first.md)
