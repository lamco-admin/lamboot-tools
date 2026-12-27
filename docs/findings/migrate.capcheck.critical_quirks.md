# migrate.capcheck.critical_quirks

<!-- finding-meta
{"id": "migrate.capcheck.critical_quirks", "kind": "finding", "title": "Capability audit found critical firmware quirks: <id_list>", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.capcheck.critical_quirks/", "needs_review": false}
-->

The audit matched one or more quirks marked critical for this hardware. The migration isn't safe until you've addressed them.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `Capability audit found critical firmware quirks: <id_list>` | `lamboot-capcheck matched one or more quirks marked 'critical' against this hardware. Migration is unsafe until these are addressed. Run 'lamboot-capcheck quirks --list' for details.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The preflight reads the quirks the audit matched and picks those marked critical. Any is critical, and the message lists their ids.

## What to do

The tool's suggestion: `Resolve quirks before retrying.`

```console
$ lamboot-capcheck quirks --list
```

## What the tool won't do for you

The migration doesn't continue while a critical quirk is unresolved.

## Related findings

- [`capcheck.quirk.QUIRK`](capcheck.quirk.QUIRK.md)
- [`migrate.capcheck.clean`](migrate.capcheck.clean.md)
