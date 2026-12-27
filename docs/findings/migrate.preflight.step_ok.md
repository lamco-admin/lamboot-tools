# migrate.preflight.step_ok

<!-- finding-meta
{"id": "migrate.preflight.step_ok", "kind": "finding", "title": "Check passed: <name>", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.step_ok/", "needs_review": false}
-->

One check of the conversion's first phase found nothing to refuse.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Check passed: <name>` | `The <name> check found nothing to refuse.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

preflight lists it so that you can see every check that ran. Info.

## What to do

Nothing to do.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
