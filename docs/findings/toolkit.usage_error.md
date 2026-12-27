# toolkit.usage_error

<!-- finding-meta
{"id": "toolkit.usage_error", "kind": "finding", "title": "Usage error", "tool": "lib", "tools": ["lib"], "category": "toolkit", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/toolkit.usage_error/", "needs_review": false}
-->

You gave the tool a command line it can't use: an unknown flag, a missing argument or a bad value.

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
| error | fail | `Usage error` | `<1>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool called its usage-error function, which prints the message, emits this finding in --json mode and exits 1.

## What to do

```console
$ lamboot-toolkit help
```

Each tool also prints its own subcommands and flags with --help.

## What the tool won't do for you

This finding reports why a run stopped. The tool changed nothing after it.

## Related findings

- [`toolkit.fatal_error`](toolkit.fatal_error.md)
