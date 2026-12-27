# migrate.phase4.boot_code_restored

<!-- finding-meta
{"id": "migrate.phase4.boot_code_restored", "kind": "finding", "title": "The disk was put back as it was", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "phase4", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.phase4.boot_code_restored/", "needs_review": false}
-->

The conversion didn't reach a verified GRUB for BIOS, so the first MiB of the disk was put back from the backup. The disk is MBR again.

## Facts

- Tool: `lamboot-migrate`
- Category: `phase4`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `The disk was put back as it was` | `The conversion of <disk> didn't reach a verified GRUB for BIOS, so its first MiB was put back from <backup> and compared. The disk is MBR again.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

An error, Ctrl-C, TERM or HUP between the write of the new partition table and the verified GRUB install. The first MiB equals the backup after the restore. Warning.

## What to do

The tool's suggestion: `Fix what stopped the conversion, then run it again.`

Fix what stopped the run (its messages name it), then run the conversion again.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
