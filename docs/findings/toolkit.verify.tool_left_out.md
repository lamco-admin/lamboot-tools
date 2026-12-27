# toolkit.verify.tool_left_out

<!-- finding-meta
{"id": "toolkit.verify.tool_left_out", "kind": "finding", "title": "<INV_NAME> is optional here", "tool": "lamboot-toolkit", "tools": ["lamboot-toolkit"], "category": "toolkit", "severities": ["info"], "statuses": ["skip"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/toolkit.verify.tool_left_out/", "needs_review": false}
-->

A tool of the suite isn't installed because this package leaves it out on purpose. It isn't a fault.

## Facts

- Tool: `lamboot-toolkit`
- Category: `toolkit`
- Severities it can have: info
- Statuses it can have: skip
- Emitted from: `tools/lamboot-toolkit`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `<INV_NAME> is optional here` | `This package leaves <INV_NAME> out on purpose. It comes in a package of its own where there is one.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`lamboot-toolkit verify` reads the names in `tools-left-out` beside its library, which a package that omits tools installs. A missing tool named there is reported as optional and doesn't change the exit code.

## What to do

Nothing needs fixing. Install the tool's own package if you want it.

## What the tool won't do for you

lamboot-toolkit only inspects and dispatches; it changes nothing itself.

## Related findings

- [`toolkit.verify.tool_missing`](toolkit.verify.tool_missing.md)
