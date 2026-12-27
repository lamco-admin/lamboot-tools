# inspect.report_recovered

<!-- finding-meta
{"id": "inspect.report_recovered", "kind": "finding", "title": "boot.json isn't valid JSON; read with the tolerant reader", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "inspect", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/inspect.report_recovered/", "needs_review": false}
-->

boot.json isn't valid JSON, so lamboot-inspect read it with a tolerant reader. Its values were recovered by treating bare backslashes as path separators.

## Facts

- Tool: `lamboot-inspect`
- Category: `inspect`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot_inspect/artefacts.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `boot.json isn't valid JSON; read with the tolerant reader` | `<path> has <reason>: strict JSON stops at line <line> column <column> (<message>). Its values were recovered by treating every backslash as literal, which is what that writer meant.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

Strict parsing failed, and the tolerant parser succeeded. Warning. LamBoot 0.11.1 and later escape the path field.

## What to do

The tool's suggestion: `Upgrade LamBoot: 0.11.1 and later escape the path field.`

Upgrade LamBoot.

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`lamboot.boot_report`](lamboot.boot_report.md)
- [`inspect.artefact_parse_failed`](inspect.artefact_parse_failed.md)
