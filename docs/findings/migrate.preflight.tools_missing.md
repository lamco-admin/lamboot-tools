# migrate.preflight.tools_missing

<!-- finding-meta
{"id": "migrate.preflight.tools_missing", "kind": "finding", "title": "Required tools not found", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.tools_missing/", "needs_review": false}
-->

A program the conversion needs isn't installed, so it stopped before it changed anything.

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
| critical | fail | `Required tools not found` | `Missing: <missing>. Install with: <cmd>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The preflight checks that sgdisk, mkfs.fat, efibootmgr and the other tools are on PATH. Any missing is critical, and the message lists them.

## What to do

The tool's suggestion: `Install the missing programs.`

Install gdisk, dosfstools, efibootmgr and util-linux with your package manager.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.preflight.windows_present`](migrate.preflight.windows_present.md)
