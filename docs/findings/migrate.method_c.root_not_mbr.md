# migrate.method_c.root_not_mbr

<!-- finding-meta
{"id": "migrate.method_c.root_not_mbr", "kind": "finding", "title": "<title>", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["critical"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.method_c.root_not_mbr/", "needs_review": false}
-->

Method C was asked for, and the root disk already has an ESP or has no partition table.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `<title>` | `<why>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

Method C puts an ESP on a second disk of a system that boots by BIOS and leaves the root disk, MBR or GPT, alone. A root disk that already has an ESP, or has no partition table, is critical, and nothing is changed.

## What to do

With an ESP on the root disk, use --method A, which reuses it.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
