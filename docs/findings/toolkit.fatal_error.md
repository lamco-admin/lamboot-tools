# toolkit.fatal_error

<!-- finding-meta
{"id": "toolkit.fatal_error", "kind": "finding", "title": "Fatal error", "tool": "lib", "tools": ["lib"], "category": "toolkit", "severities": ["critical"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/toolkit.fatal_error/", "needs_review": false}
-->

A tool hit an error it couldn't recover from and stopped. The message says what.

## Facts

- Tool: the shared library
- Category: `toolkit`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `lib/lamboot-toolkit-lib.sh`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `Fatal error` | `<1>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool called its fatal-error function, which prints the message, emits this finding in --json mode and exits 1.

## What to do

Read the message. It names the missing file, bad value or failed command.

## What the tool won't do for you

This finding reports why a run stopped. The tool changed nothing after it.

## Related findings

- [`toolkit.usage_error`](toolkit.usage_error.md)
- [`toolkit.prerequisite_missing`](toolkit.prerequisite_missing.md)
