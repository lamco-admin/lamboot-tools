# migrate.preflight.step_refused

<!-- finding-meta
{"id": "migrate.preflight.step_refused", "kind": "finding", "title": "Check refused: <name>", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.step_refused/", "needs_review": false}
-->

One check of the conversion's first phase refused, and it recorded no finding of its own.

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
| error | fail | `Check refused: <name>` | `<msg>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

preflight shows the refusal's message. Error, and the exit code is 4.

## What to do

The tool's suggestion: `Fix what the message names, then run preflight again.`

Fix what the message names, then run preflight again.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
