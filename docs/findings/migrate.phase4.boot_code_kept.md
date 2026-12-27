# migrate.phase4.boot_code_kept

<!-- finding-meta
{"id": "migrate.phase4.boot_code_kept", "kind": "finding", "title": "GRUB for BIOS is in the BIOS boot partition", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "phase4", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.phase4.boot_code_kept/", "needs_review": false}
-->

After the MBR to GPT conversion GRUB for BIOS was installed again, into the BIOS boot partition, so the disk also boots under Legacy firmware.

## Facts

- Tool: `lamboot-migrate`
- Category: `phase4`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `GRUB for BIOS is in the BIOS boot partition` | `<OPT_DISK> also boots under Legacy firmware: its boot code loads GRUB from the BIOS boot partition.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

to-uefi reads the disk after grub-install: a BIOS boot partition (type EF02) exists, the boot code in the first sector points at it, and a GRUB core image starts there. Info. Not yet proven on a real guest.

## What to do

Nothing to do.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
