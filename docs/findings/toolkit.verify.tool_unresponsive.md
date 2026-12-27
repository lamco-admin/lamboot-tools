# toolkit.verify.tool_unresponsive

<!-- finding-meta
{"id": "toolkit.verify.tool_unresponsive", "kind": "finding", "title": "<INV_NAME> doesn't answer --version", "tool": "lamboot-toolkit", "tools": ["lamboot-toolkit"], "category": "toolkit", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/toolkit.verify.tool_unresponsive/", "needs_review": false}
-->

A core tool is installed but prints no version when asked.

## Facts

- Tool: `lamboot-toolkit`
- Category: `toolkit`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-toolkit`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `<INV_NAME> doesn't answer --version` | `<INV_PATH> printed no version.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`lamboot-toolkit verify` runs each tool with --version. Empty output is an error.

## What to do

The tool's suggestion: `Reinstall the tool.`

Reinstall the tool or the package that owns it.

## What the tool won't do for you

lamboot-toolkit only inspects and dispatches; it changes nothing itself.

## Related findings

- [`toolkit.verify.tool_missing`](toolkit.verify.tool_missing.md)
