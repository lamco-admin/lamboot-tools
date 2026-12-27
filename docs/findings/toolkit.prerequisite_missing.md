# toolkit.prerequisite_missing

<!-- finding-meta
{"id": "toolkit.prerequisite_missing", "kind": "finding", "title": "Prerequisite missing", "tool": "lib", "tools": ["lib"], "category": "toolkit", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/toolkit.prerequisite_missing/", "needs_review": false}
-->

A program or file the command needs isn't there, so it stopped.

## Facts

- Tool: the shared library
- Category: `toolkit`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `lib/lamboot-toolkit-lib.sh`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Prerequisite missing` | `<1>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool called its prerequisite function, which prints what's missing, emits this finding in --json mode and exits 7. Running a command that needs root as a normal user also exits 7.

## What to do

Install the program the message names, or re-run the command as root if it says it needs root.

## What the tool won't do for you

This finding reports why a run stopped. The tool changed nothing after it.

## Related findings

- [`toolkit.fatal_error`](toolkit.fatal_error.md)
