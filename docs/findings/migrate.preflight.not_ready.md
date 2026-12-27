# migrate.preflight.not_ready

<!-- finding-meta
{"id": "migrate.preflight.not_ready", "kind": "finding", "title": "A tool is missing", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.not_ready/", "needs_review": false}
-->

A preflight found a refusal or a missing tool.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `A tool is missing` | `preflight couldn't finish: a program the conversion needs isn't installed (see the list above).` |
| error | fail | `Not ready for to-uefi` | `<MIGRATE_PREFLIGHT_REFUSED> check(s) refused; to-uefi would stop at the first of them. Nothing was changed.<how>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

One or more checks refused, or a program the conversion needs isn't installed. Error; the exit code is 4 for a refusal and 7 for a missing tool.

## What to do

The tool's suggestions, by case:

- `Install the tools named above.`
- `Fix what the findings name, then run preflight again.`

Fix the findings above it, then run preflight again.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
