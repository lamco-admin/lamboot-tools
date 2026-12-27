# toolkit.wrapped_exit

<!-- finding-meta
{"id": "toolkit.wrapped_exit", "kind": "finding", "title": "Wrapped program failed", "tool": "lib", "tools": ["lib"], "category": "toolkit", "severities": ["error"], "statuses": ["fail"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/toolkit.wrapped_exit/", "needs_review": false}
-->

A program the tool wrapped exited with a code the toolkit has no name for. The tool passes the code through.

## Facts

- Tool: the shared library
- Category: `toolkit`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `lib/lamboot-toolkit-lib.sh`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Wrapped program failed` | `<2>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool mapped the wrapped program's exit code. Codes 1, 4, 7 and 8 have their own findings; any other non-zero code becomes this error.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding reports why a run stopped. The tool changed nothing after it.

## Related findings

- [`toolkit.fatal_error`](toolkit.fatal_error.md)
