# repair.lamboot.mark_success_disabled

<!-- finding-meta
{"id": "repair.lamboot.mark_success_disabled", "kind": "finding", "title": "lamboot-mark-success.service not enabled", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_lamboot", "severities": ["warning"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.lamboot.mark_success_disabled/", "needs_review": false}
-->

lamboot-mark-success.service isn't enabled, so the crash counter never resets after a good boot.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_lamboot`
- Severities it can have: warning
- Statuses it can have: fail
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | fail | `lamboot-mark-success.service not enabled` | `Crash-loop recovery won't work until the service runs on boot.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool asks systemctl whether the unit is enabled. Not enabled is a warning, and the plan enables it.

## What to do

The tool's suggestion: `Enable the service.`

```console
$ sudo systemctl enable lamboot-mark-success.service
```

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`lamboot.mark_success`](lamboot.mark_success.md)
