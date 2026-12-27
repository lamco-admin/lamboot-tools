# toolkit.refused_unsafe

<!-- finding-meta
{"id": "toolkit.refused_unsafe", "kind": "finding", "title": "Operation refused by safety check", "tool": "lib", "tools": ["lib"], "category": "toolkit", "severities": ["critical"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/toolkit.refused_unsafe/", "needs_review": false}
-->

The tool refused to go on because a safety check said the step would be unsafe. It changed nothing.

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
| critical | fail | `Operation refused by safety check` | `<1>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool called its refusal function, which prints the reason, emits this finding in --json mode and exits 4. The message names the check.

## What to do

Read the reason and remove the cause. Don't add --force unless you've confirmed the check is wrong for your case.

## What the tool won't do for you

The tool stopped before it changed anything.

## Related findings

- [`toolkit.fatal_error`](toolkit.fatal_error.md)
