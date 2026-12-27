# toolkit.not_applicable

<!-- finding-meta
{"id": "toolkit.not_applicable", "kind": "finding", "title": "Not applicable", "tool": "lib", "tools": ["lib"], "category": "toolkit", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/toolkit.not_applicable/", "needs_review": false}
-->

The command doesn't apply here, for example --offline on a subcommand with no offline form.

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
| error | fail | `Not applicable` | `<1>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool called its not-applicable function, which prints why, emits this finding in --json mode and exits 6.

## What to do

Read the message. It says which flag or subcommand doesn't apply.

## What the tool won't do for you

This finding reports why a run stopped. The tool changed nothing after it.

## Related findings

- [`toolkit.usage_error`](toolkit.usage_error.md)
