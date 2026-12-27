# trust.unknown_event

<!-- finding-meta
{"id": "trust.unknown_event", "kind": "finding", "title": "Trust log holds an unknown event (newer LamBoot?)", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "boot", "severities": ["info"], "statuses": ["info"], "remediation": "manual", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/trust.unknown_event/", "needs_review": false}
-->

The trust log holds event names this lamboot-inspect doesn't know, probably from a newer LamBoot. They're shown and not judged.

## Facts

- Tool: `lamboot-inspect`
- Category: `boot`
- Severities it can have: info
- Statuses it can have: info
- Emitted from: `tools/lamboot_inspect/diagnose.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | info | `Trust log holds an unknown event (newer LamBoot?)` | `<value> event name(s) this lamboot-inspect doesn't know: <value>. They are shown as logged and not judged.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The rule compares event names with its vocabulary. Unknown names are info.

## What to do

The tool's suggestion: `Update lamboot-inspect to the version that ships with this LamBoot.`

Update lamboot-inspect.

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`trust.schema_violation`](trust.schema_violation.md)
