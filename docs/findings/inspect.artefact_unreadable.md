# inspect.artefact_unreadable

<!-- finding-meta
{"id": "inspect.artefact_unreadable", "kind": "finding", "title": "Requires root: the <label> can't be read", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "inspect", "severities": ["warning"], "statuses": ["skip"], "remediation": "command", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/inspect.artefact_unreadable/", "needs_review": false}
-->

The file exists but this user can't read it. The ESP is usually mounted so that only root can.

## Facts

- Tool: `lamboot-inspect`
- Category: `inspect`
- Severities it can have: warning
- Statuses it can have: skip
- Emitted from: `tools/lamboot_inspect/artefacts.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | skip | `Requires root: the <label> can't be read` | `<value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The command tried to open the artefact and was refused. Warning skip.

## What to do

The tool's suggestion: `Run lamboot-inspect as root.`

```console
$ sudo lamboot-inspect summary
```

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`inspect.artefact_missing`](inspect.artefact_missing.md)
