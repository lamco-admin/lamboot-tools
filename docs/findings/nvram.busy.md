# nvram.busy

<!-- finding-meta
{"id": "nvram.busy", "kind": "finding", "title": "Another run is active", "tool": "lamboot-nvram", "tools": ["lamboot-nvram"], "category": "nvram", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/nvram.busy/", "needs_review": false}
-->

Another lamboot-nvram run holds the lock.

## Facts

- Tool: `lamboot-nvram`
- Category: `nvram`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot_nvram/cli.py`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Another run is active` | `another lamboot run is active (<holder>); wait for it to finish` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool tried to take its run lock and found it held. Error.

## What to do

The tool's suggestion: `another lamboot run is active (<holder>); wait for it to finish.`

The fix is manual. The tool names no command for it.

## What the tool won't do for you

lamboot-nvram clean removes nothing without `--apply`, and it takes a backup before it does.

## Related findings

- [`toolkit.busy`](toolkit.busy.md)
