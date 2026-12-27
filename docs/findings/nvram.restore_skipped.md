# nvram.restore_skipped

<!-- finding-meta
{"id": "nvram.restore_skipped", "kind": "finding", "title": "<value>", "tool": "lamboot-nvram", "tools": ["lamboot-nvram"], "category": "nvram", "severities": ["warning"], "statuses": ["skip"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/nvram.restore_skipped/", "needs_review": false}
-->

An entry in the backup wasn't restored.

## Facts

- Tool: `lamboot-nvram`
- Category: `nvram`
- Severities it can have: warning
- Statuses it can have: skip
- Emitted from: `tools/lamboot_nvram/cli.py`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | skip | `<value>` | `<reason>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The restore skips an entry it can't safely recreate. The message says why. Warning.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-nvram clean removes nothing without `--apply`, and it takes a backup before it does.

## Related findings

- [`nvram.restore`](nvram.restore.md)
