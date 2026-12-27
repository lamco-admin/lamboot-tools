# toolkit.nothing_to_do

<!-- finding-meta
{"id": "toolkit.nothing_to_do", "kind": "finding", "title": "Nothing to do", "tool": "lib", "tools": ["lib"], "category": "toolkit", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/toolkit.nothing_to_do/", "needs_review": false}
-->

The command ran and found nothing to change.

## Facts

- Tool: the shared library
- Category: `toolkit`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `lib/lamboot-toolkit-lib.sh`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Nothing to do` | `<1>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool called its nothing-to-do function, which prints the message, emits this info finding in --json mode and exits 3.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding reports why a run stopped. The tool changed nothing after it.

## Related findings

- [`toolkit.fatal_error`](toolkit.fatal_error.md)
