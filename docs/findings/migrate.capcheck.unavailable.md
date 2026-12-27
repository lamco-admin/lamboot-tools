# migrate.capcheck.unavailable

<!-- finding-meta
{"id": "migrate.capcheck.unavailable", "kind": "finding", "title": "lamboot-capcheck not installed; skipping readiness audit", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.capcheck.unavailable/", "needs_review": false}
-->

lamboot-capcheck isn't installed, so the preflight skipped the firmware capability audit.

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
| info | pass | `lamboot-capcheck not installed; skipping readiness audit` | `Install lamboot-capcheck for a full firmware capability audit before migration.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The preflight checks that the lamboot-capcheck program is on PATH. Info.

## What to do

Install lamboot-capcheck (bundled with lamboot-tools) to get the audit.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.capcheck.no_jq`](migrate.capcheck.no_jq.md)
