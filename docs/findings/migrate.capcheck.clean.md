# migrate.capcheck.clean

<!-- finding-meta
{"id": "migrate.capcheck.clean", "kind": "finding", "title": "Capability audit clean", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.capcheck.clean/", "needs_review": false}
-->

The firmware capability audit found no critical problem.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Capability audit clean` | `lamboot-capcheck reports no critical findings.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The audit's critical quirk list was empty. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.capcheck.warnings`](migrate.capcheck.warnings.md)
