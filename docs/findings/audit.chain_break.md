# audit.chain_break

<!-- finding-meta
{"id": "audit.chain_break", "kind": "finding", "title": "Trust-log integrity issue", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "boot", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/audit.chain_break/", "needs_review": false}
-->

The trust log's integrity check found violations: it may be truncated or altered.

## Facts

- Tool: `lamboot-inspect`
- Category: `boot`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot_inspect/diagnose.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Trust-log integrity issue` | `<value> schema/integrity violation(s) — the log may be truncated or altered.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The reader counts schema and integrity violations. Any is a warning with the count.

## What to do

The tool's suggestion: `Compare against retained history.`

```console
$ lamboot-inspect history
```

Also useful:

```console
$ lamboot-inspect trust-log --strict
```

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`trust.schema_violation`](trust.schema_violation.md)
- [`audit.kernel_mismatch`](audit.kernel_mismatch.md)
