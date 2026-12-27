# repair.verify.summary

<!-- finding-meta
{"id": "repair.verify.summary", "kind": "finding", "title": "Verification: <pass> checks passed, <fail> failed", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.verify.summary/", "needs_review": false}
-->

The closing line of a repair run: how many verification checks passed and failed.

## Facts

- Tool: `lamboot-repair`
- Category: `repair`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Verification: <pass> checks passed, <fail> failed` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

After the steps, the tool re-reads LamBoot's boot state and counts the checks. Always info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`migrate.verify.boot_mode`](migrate.verify.boot_mode.md)
