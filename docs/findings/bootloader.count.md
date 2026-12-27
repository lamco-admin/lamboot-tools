# bootloader.count

<!-- finding-meta
{"id": "bootloader.count", "kind": "finding", "title": "Bootloader check skipped", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "bootloader", "severities": ["critical", "warning", "info"], "statuses": ["fail", "pass", "skip", "warn"], "remediation": "command", "risks": ["moderate", "safe"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/bootloader.count/", "needs_review": false}
-->

Counts the bootloader binaries found on the ESP. A system with no bootloader can't boot from its disk.

## Facts

- Tool: `lamboot-diagnose`
- Category: `bootloader`
- Severities it can have: critical, warning, info
- Statuses it can have: fail, pass, skip, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `No bootloader binaries found on ESP` | `The ESP at <DIAG_ESP_MOUNT> holds no EFI binary under EFI/ and no UKI; system may not boot.` |
| warning | warn | `No recognized bootloader on the ESP` | `<DIAG_OTHER_EFI> EFI binaries are there under EFI/, but none is a boot manager this scan knows, so it can't say whether the system boots.` |
| info | skip | `Bootloader check skipped` | `can't read the ESP at <DIAG_ESP_MOUNT>` |
| info | pass | `<found> bootloader(s) detected on ESP` | `<what>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan looks under EFI/ for LamBoot, GRUB, systemd-boot, rEFInd, Limine and the Windows Boot Manager, and for shim and UKIs. One or more bootloaders is info. EFI binaries under EFI/ that it doesn't recognize give a warning. An ESP with no EFI binary and no UKI is critical. If the user can't read the ESP, the finding is a skip that says it needs root.

## What to do

The tool's suggestions, by case:

- `Check what the firmware boots.`
- `Install a bootloader.`

```console
$ efibootmgr -v
$ sudo lamboot-repair
```

Also useful:

```console
$ lamboot-repair --plan-only
```

If the repair plan has nothing for it, reinstall your distribution's bootloader package, or install LamBoot with lamboot-install.

Risk the tool assigns to the fix: moderate, safe.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`bootloader.NAME.present`](bootloader.NAME.present.md)
- [`esp.mounted`](esp.mounted.md)
- [`kernel.count`](kernel.count.md)
