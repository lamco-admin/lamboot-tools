# repair.lamboot.stuck_booting

<!-- finding-meta
{"id": "repair.lamboot.stuck_booting", "kind": "finding", "title": "LamBoot stuck in Booting state", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_lamboot", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.lamboot.stuck_booting/", "needs_review": false}
-->

LamBoot's state is Booting, so the previous boot may not have reached the mark-success step.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_lamboot`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `LamBoot stuck in Booting state` | `Previous boot may not have reached mark-success.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool reads LamBoot's state from NVRAM. State 1 is a warning, and the plan resets it to BootedOK.

## What to do

The tool's suggestion: `Reset state to BootedOK.`

```console
$ sudo lamboot-repair --auto
```

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`vm.lamboot_state`](vm.lamboot_state.md)
- [`repair.lamboot.mark_success_disabled`](repair.lamboot.mark_success_disabled.md)
- [`lamboot.mark_success`](lamboot.mark_success.md)
