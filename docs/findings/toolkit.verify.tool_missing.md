# toolkit.verify.tool_missing

<!-- finding-meta
{"id": "toolkit.verify.tool_missing", "kind": "finding", "title": "<INV_NAME> is not installed", "tool": "lamboot-toolkit", "tools": ["lamboot-toolkit"], "category": "toolkit", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/toolkit.verify.tool_missing/", "needs_review": false}
-->

A core tool of the suite isn't on PATH.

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
| error | fail | `<INV_NAME> is not installed` | `A core tool of the suite isn't on PATH.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`lamboot-toolkit verify` looks for each core tool. A missing one is an error.

## What to do

The tool's suggestion: `Install the lamboot-tools package.`

```console
$ lamboot-toolkit verify
```

Install the lamboot-tools package.

## What the tool won't do for you

lamboot-toolkit only inspects and dispatches; it changes nothing itself.

## Related findings

- [`toolkit.verify.tool_unresponsive`](toolkit.verify.tool_unresponsive.md)
