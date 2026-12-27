# migrate.capcheck.warnings

<!-- finding-meta
{"id": "migrate.capcheck.warnings", "kind": "finding", "title": "Capability audit surfaced <warn_count> non-critical issue(s)", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.capcheck.warnings/", "needs_review": false}
-->

The audit raised non-critical issues. They don't block the migration but deserve a look.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Capability audit surfaced <warn_count> non-critical issue(s)` | `These will not block migration but should be reviewed: <sample>. Run 'lamboot-doctor' after migration.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The preflight counts the non-critical findings in the audit. Any is a warning with a sample.

## What to do

```console
$ lamboot-doctor check
```

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.capcheck.critical_quirks`](migrate.capcheck.critical_quirks.md)
