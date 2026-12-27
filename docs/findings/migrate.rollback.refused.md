# migrate.rollback.refused

<!-- finding-meta
{"id": "migrate.rollback.refused", "kind": "finding", "title": "Rollback refused", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "rollback", "severities": ["critical"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.rollback.refused/", "needs_review": false}
-->

The rollback stopped before it changed any disk, because a check on the backup or the disk failed.

## Facts

- Tool: `lamboot-migrate`
- Category: `rollback`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `Rollback refused` | `<2>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The command runs its checks first. Any failure is critical and the message says what to fix. No disk was changed.

## What to do

The tool's suggestion: `No disk was changed; see the message for what to fix.`

Fix what the message names and run the rollback again.

## What the tool won't do for you

`rollback` checks the backup before it writes, and it asks before it writes: `--yes` answers the prompt, except for the disk the running system is on, which needs the word `restore-running-disk`. It changes nothing when this finding appears.

## Related findings

- [`migrate.verify.rollback_ready`](migrate.verify.rollback_ready.md)
