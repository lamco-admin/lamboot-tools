# migrate.conversion.not_bootable

<!-- finding-meta
{"id": "migrate.conversion.not_bootable", "kind": "finding", "title": "The converted disk does not boot", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "to-uefi", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.conversion.not_bootable/", "needs_review": false}
-->

The disk was converted and doesn't boot under UEFI.

## Facts

- Tool: `lamboot-migrate`
- Category: `to-uefi`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `The converted disk does not boot` | `<state>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The run ended after the conversion without a usable loader at \EFI\BOOT\BOOTX64.EFI. The finding says whether the disk still boots under Legacy firmware. Critical.

## What to do

The tool's suggestion: `Resume the run, or roll back.`

```console
$ sudo lamboot-migrate rollback --backup-dir <OPT_BACKUP_DIR>
```

Fix what stopped the run and resume it with --stage, or run sudo lamboot-migrate rollback with the backup directory the run printed. Don't reboot a disk that boots under neither firmware.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
