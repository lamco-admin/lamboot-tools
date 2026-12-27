# inspect.no_trust_log

<!-- finding-meta
{"id": "inspect.no_trust_log", "kind": "finding", "title": "No <what> to judge", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "inspect", "severities": ["info"], "statuses": ["info"], "remediation": "none", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/inspect.no_trust_log/", "needs_review": false}
-->

There's no trust log to judge on this host.

## Facts

- Tool: `lamboot-inspect`
- Category: `inspect`
- Severities it can have: info
- Statuses it can have: info
- Emitted from: `tools/lamboot_inspect/cli.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | info | `No <what> to judge` | `No <what> was found on this host, so there's nothing to report.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`diagnose` found no trust log. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`inspect.no_artefacts`](inspect.no_artefacts.md)
