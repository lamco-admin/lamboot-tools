# migrate.preflight.bios_boot

<!-- finding-meta
{"id": "migrate.preflight.bios_boot", "kind": "finding", "title": "Legacy BIOS boot is kept", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.bios_boot/", "needs_review": false}
-->

The conversion keeps Legacy BIOS boot: It makes a BIOS boot partition and installs GRUB for BIOS into it.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Legacy BIOS boot is kept` | `<2>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

GRUB's boot code and core image are on the disk, the i386-pc modules and grub-install exist, and there is room before the first partition (sector 2048 or later) or 1 MiB beside the ESP. Info.

## What to do

Nothing to do.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
