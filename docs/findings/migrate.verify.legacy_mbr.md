# migrate.verify.legacy_mbr

<!-- finding-meta
{"id": "migrate.verify.legacy_mbr", "kind": "finding", "title": "The disk has an MBR partition table", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "verify", "severities": ["warning", "info"], "statuses": ["fail", "pass", "skip"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.verify.legacy_mbr/", "needs_review": false}
-->

Whether the converted disk also boots under Legacy firmware.

## Facts

- Tool: `lamboot-migrate`
- Category: `verify`
- Severities it can have: warning, info
- Statuses it can have: fail, pass, skip
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | fail | `GRUB was removed, so the Legacy fallback has ended` | `GRUB was removed after the conversion. The BIOS boot partition of <disk> still holds its core, but nothing keeps the menu and modules it reads, so don't count on Legacy boot.` |
| warning | fail | `The disk boots under UEFI only` | `<disk> has no BIOS boot partition with a GRUB core that its boot code loads, so switching the firmware to Legacy doesn't boot it. To go back to Legacy boot, run rollback from the UEFI-booted system.` |
| info | skip | `The disk has an MBR partition table` | `<disk> has an MBR partition table, so it isn't converted: it was rolled back, or never was.` |
| info | skip | `Legacy boot not checked: sgdisk isn't installed` | `Whether <disk> has a BIOS boot partition can't be read without sgdisk.` |
| info | pass | `The disk boots under Legacy firmware too` | `The boot code of <disk> loads GRUB from its BIOS boot partition.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

verify reports it does only when the disk has a BIOS boot partition (type EF02), its boot code points at that partition and a GRUB core image starts there. Otherwise a warning: The disk boots under UEFI only. Check 11's result doesn't change.

## What to do

The tool's suggestions, by case:

- `Put GRUB back before relying on Legacy boot.`
- `Roll back from the UEFI-booted system to return to Legacy boot.`

```console
$ sudo lamboot-migrate remove-grub rollback
$ sudo lamboot-migrate rollback --backup-dir <dir>
```

To go back to Legacy boot, run sudo lamboot-migrate rollback from the UEFI-booted system.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.
