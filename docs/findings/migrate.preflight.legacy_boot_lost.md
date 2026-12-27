# migrate.preflight.legacy_boot_lost

<!-- finding-meta
{"id": "migrate.preflight.legacy_boot_lost", "kind": "finding", "title": "After the conversion the disk will NOT boot under Legacy firmware", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.legacy_boot_lost/", "needs_review": false}
-->

The converted disk will not boot under Legacy firmware.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `After the conversion the disk will NOT boot under Legacy firmware` | `<OPT_DISK> boots under UEFI only once converted, because <1>. To go back to Legacy boot, run rollback from the UEFI-booted system.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The boot loader in the first sector isn't GRUB, GRUB's i386-pc modules or grub-install are missing, or there is no room for a BIOS boot partition. to-uefi asks for the word no-legacy-boot (--yes answers it). Warning.

## What to do

The tool's suggestion: `Keep in mind that rollback from the UEFI-booted system is the way back.`

If you need Legacy boot afterwards, fix what the finding names before you convert. After converting, rollback from the UEFI-booted system is the way back.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
