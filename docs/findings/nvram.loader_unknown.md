# nvram.loader_unknown

<!-- finding-meta
{"id": "nvram.loader_unknown", "kind": "finding", "title": "Loader path unknown", "tool": "lamboot-nvram", "tools": ["lamboot-nvram"], "category": "nvram", "severities": ["info"], "statuses": ["skip"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/nvram.loader_unknown/", "needs_review": false}
-->

The tool couldn't read the loader path of a boot entry, so it can't judge that entry.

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
| info | skip | `Loader path unknown` | `<n>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

A device path the parser doesn't read leaves the loader unknown. The entry is reported as an info skip and isn't removed on a guess.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`nvram.CATEGORY`](nvram.CATEGORY.md)
