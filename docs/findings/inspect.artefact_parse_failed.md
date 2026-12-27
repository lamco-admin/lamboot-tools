# inspect.artefact_parse_failed

<!-- finding-meta
{"id": "inspect.artefact_parse_failed", "kind": "finding", "title": "The <label> couldn't be parsed", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "inspect", "severities": ["error", "warning"], "statuses": ["fail", "warn"], "remediation": "command", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/inspect.artefact_parse_failed/", "needs_review": false}
-->

An artefact exists but can't be parsed.

## Facts

- Tool: `lamboot-inspect`
- Category: `inspect`
- Severities it can have: error, warning
- Statuses it can have: fail, warn
- Emitted from: `tools/lamboot_inspect/artefacts.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error/warning | fail/warn | `The <label> couldn't be parsed` | `<path>: <message><pos>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The command parsed the file and hit a syntax or schema error. The finding is an error, or a warning when the file is only partly usable. The message gives the line and column.

## What to do

The tool's suggestion: `Keep a copy of the file and attach it to a bug report.`

```console
$ sudo lamboot-inspect dump
```

Keep a copy of the file and attach it to a bug report:

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`inspect.report_recovered`](inspect.report_recovered.md)
- [`trust.schema_violation`](trust.schema_violation.md)
