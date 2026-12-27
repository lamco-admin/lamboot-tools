# nvram.category_skipped

<!-- finding-meta
{"id": "nvram.category_skipped", "kind": "finding", "title": "Category <c> not evaluated", "tool": "lamboot-nvram", "tools": ["lamboot-nvram"], "category": "nvram", "severities": ["info"], "statuses": ["skip"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/nvram.category_skipped/", "needs_review": false}
-->

One category of stale-entry check couldn't be evaluated, so the tool says what it couldn't judge instead of calling it clean.

## Facts

- Tool: `lamboot-nvram`
- Category: `nvram`
- Severities it can have: info
- Statuses it can have: skip
- Emitted from: `tools/lamboot_nvram/cli.py`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `Category <c> not evaluated` | `<value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

When the data for a category isn't available (for example no partition list for the dangling check), the tool reports an info skip with the reason.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`nvram.CATEGORY`](nvram.CATEGORY.md)
