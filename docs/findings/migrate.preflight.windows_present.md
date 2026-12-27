# migrate.preflight.windows_present

<!-- finding-meta
{"id": "migrate.preflight.windows_present", "kind": "finding", "title": "<detail>", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["critical"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.windows_present/", "needs_review": false}
-->

A Windows partition or boot manager is on the disk. Converting MBR to GPT would need the Windows BCD rewritten, and the tool doesn't do that.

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
| critical | fail | `<detail>` | `Windows dual-boot with MBR→GPT conversion requires BCD rewriting, not automated in v1.0.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The preflight looks for Windows-typed partitions (MBR types 0x07 and 0x27) and for the Windows boot manager. Either is critical.

## What to do

The tool's suggestion: `Manual dual-boot migration.`

Migrate a dual-boot disk by hand.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
