# boot_mode.uefi

<!-- finding-meta
{"id": "boot_mode.uefi", "kind": "finding", "title": "Boot mode check skipped (offline)", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "boot_mode", "severities": ["warning", "info"], "statuses": ["pass", "skip", "warn"], "remediation": "command", "risks": ["destructive"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/boot_mode.uefi/", "needs_review": false}
-->

Says whether the system started in UEFI mode or in BIOS (legacy) mode. LamBoot only works in UEFI mode.

## Facts

- Tool: `lamboot-diagnose`
- Category: `boot_mode`
- Severities it can have: warning, info
- Statuses it can have: pass, skip, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `System is booted in BIOS/Legacy mode` | `Consider BIOS→UEFI migration for modern boot support.` |
| info | skip | `Boot mode check skipped (offline)` | `the firmware mode of a disk isn't recorded on the disk` |
| info | pass | `Booted in UEFI mode` | `Firmware is UEFI; /sys/firmware/efi is present.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan looks for the directory /sys/firmware/efi. If it exists the machine booted through UEFI firmware and the finding is a pass. If it's missing the finding is a warning that the system booted in BIOS mode. With --offline the scan can't know, because a disk doesn't record how it was booted, so it reports a skip.

## What to do

The tool's suggestion: `Convert to UEFI with lamboot-migrate.`

```console
$ sudo lamboot-migrate to-uefi
```

Also useful:

```console
$ lamboot-migrate status
```

To move a BIOS system to UEFI, plan the move with the migrate tool and read its dry run before you let it change anything.

Risk the tool assigns to the fix: destructive.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`partition_table.type`](partition_table.type.md)
- [`migrate.to_lamboot.not_uefi`](migrate.to_lamboot.not_uefi.md)
- [`migrate.verify.boot_mode`](migrate.verify.boot_mode.md)
