# migrate.capcheck.no_output

<!-- finding-meta
{"id": "migrate.capcheck.no_output", "kind": "finding", "title": "lamboot-capcheck produced no output", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["warning"], "statuses": ["warn"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.capcheck.no_output/", "needs_review": false}
-->

lamboot-capcheck ran and printed nothing, so the migration goes on without the audit.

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
| warning | warn | `lamboot-capcheck produced no output` | `Could not run capcheck (permissions? offline mode?). Proceeding without capability audit.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The preflight ran the audit and got an empty result. Warning. Permissions and offline mode are the usual causes.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.capcheck.unavailable`](migrate.capcheck.unavailable.md)
