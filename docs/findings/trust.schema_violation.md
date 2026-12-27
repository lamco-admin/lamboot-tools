# trust.schema_violation

<!-- finding-meta
{"id": "trust.schema_violation", "kind": "finding", "title": "Trust-log schema violation", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "trust", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/trust.schema_violation/", "needs_review": false}
-->

The trust log has a line that breaks the log's schema.

## Facts

- Tool: `lamboot-inspect`
- Category: `trust`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot_inspect/cli.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Trust-log schema violation` | `<value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The parser found lines that don't match the schema. Warning, with the count.

## What to do

```console
$ lamboot-inspect trust-log --strict
```

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`audit.chain_break`](audit.chain_break.md)
- [`inspect.artefact_parse_failed`](inspect.artefact_parse_failed.md)
