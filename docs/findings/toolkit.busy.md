# toolkit.busy

<!-- finding-meta
{"id": "toolkit.busy", "kind": "finding", "title": "Another run is active", "tool": "lib", "tools": ["lib"], "category": "toolkit", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/toolkit.busy/", "needs_review": false}
-->

Another run of a toolkit tool holds the run lock. Two runs at once could corrupt the same files.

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
| error | fail | `Another run is active` | `<1>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool tried to take the lock and found it held, so it exited 8. A lock left by a crashed run is released when its process ends.

## What to do

Wait for the other run to finish, or find it with `ps` if you didn't start one.

## What the tool won't do for you

This finding reports why a run stopped. The tool changed nothing after it.

## Related findings

- [`toolkit.fatal_error`](toolkit.fatal_error.md)
