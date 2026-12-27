# boot_entries.count

<!-- finding-meta
{"id": "boot_entries.count", "kind": "finding", "title": "No UEFI boot entries in the variable store", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "boot_entries", "severities": ["error", "warning", "info"], "statuses": ["fail", "pass", "skip"], "remediation": "command", "risks": ["moderate"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/boot_entries.count/", "needs_review": false}
-->

Counts the boot entries stored in firmware NVRAM (the Boot#### variables). No entries means the firmware has nothing to try except the fallback path.

## Facts

- Tool: `lamboot-diagnose`
- Category: `boot_entries`
- Severities it can have: error, warning, info
- Statuses it can have: fail, pass, skip
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `No UEFI boot entries in the variable store` | `The image holds 0 Boot#### variables.` |
| error | fail | `No UEFI boot entries in NVRAM` | `efibootmgr shows 0 entries.` |
| warning | skip | `efibootmgr not installed` | `Cannot enumerate UEFI boot entries.` |
| info | pass | `<n> UEFI boot entries in the variable store` |  |
| info | skip | `UEFI boot entries skipped (offline)` | `the entries live in the firmware's variable store, not on the disk` |
| info | skip | `UEFI boot entries — skipped (BIOS boot)` | `Not booted via UEFI; no boot entries to enumerate.` |
| info | pass | `<entries> UEFI boot entries in NVRAM` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan runs efibootmgr and counts its entries. Zero is an error. If efibootmgr isn't installed the finding is a warning skip. It's an info skip when the system booted in BIOS mode, or with --offline, because the entries live in firmware and not on the disk.

## What to do

The tool's suggestions, by case:

- `Reinstall the bootloader to create a boot entry.`
- `Install efibootmgr.`

```console
$ sudo lamboot-repair
$ sudo apt install efibootmgr || sudo dnf install efibootmgr
```

Also useful:

```console
$ lamboot-repair --plan-only
```

Install efibootmgr from your distribution's package manager, then run the scan again.

Risk the tool assigns to the fix: moderate.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`boot_entries.bootorder`](boot_entries.bootorder.md)
- [`repair.nvram.no_entries`](repair.nvram.no_entries.md)
- [`migrate.verify.efibootmgr`](migrate.verify.efibootmgr.md)
