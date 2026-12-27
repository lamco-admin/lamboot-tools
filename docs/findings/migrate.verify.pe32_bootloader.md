# migrate.verify.pe32_bootloader

<!-- finding-meta
{"id": "migrate.verify.pe32_bootloader", "kind": "finding", "title": "Check 7: Bootloader not checked", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "verify", "severities": ["critical", "error", "warning", "info"], "statuses": ["fail", "pass", "skip"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.verify.pe32_bootloader/", "needs_review": false}
-->

Check 7: a bootloader binary on the ESP must be a PE32+ executable, the format UEFI loads.

## Facts

- Tool: `lamboot-migrate`
- Category: `verify`
- Severities it can have: critical, error, warning, info
- Statuses it can have: fail, pass, skip
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `Check 7: Bootloader is NOT PE32+` | `<found> is not a UEFI binary (may be BIOS GRUB instead).` |
| error | fail | `Check 7: No bootloader binary found` | `No lambootx64.efi, shimx64.efi, shim.efi, grubx64.efi, grub.efi or systemd-bootx64.efi on the ESP.` |
| warning/info | skip | `Check 7: Bootloader not checked` | `The ESP isn't readable by this user, or isn't mounted.` |
| info | pass | `Check 7: Bootloader is PE32+ (EFI application)` | `<valid> is a valid UEFI binary.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

verify looks for lambootx64.efi, shimx64.efi, grubx64.efi or systemd-bootx64.efi and tests that the first one it finds is PE32+. A valid one is info. None found is an error. A file that isn't PE32+ (it can be BIOS GRUB) is critical.

## What to do

The tool's suggestions, by case:

- `Run lamboot-migrate verify as root.`
- `Reinstall the bootloader.`
- `Reinstall with --target=x86_64-efi.`

Reinstall the bootloader for the x86_64-efi target.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Example output

```text
  ✓ Check 7: Bootloader is PE32+ (EFI application) — /boot/efi/EFI/fedora/shimx64.efi is a valid UEFI binary.
```

From `lamboot-migrate verify` on a Fedora 45 guest fixture.

## Related findings

- [`bootloader.NAME.pe_format`](bootloader.NAME.pe_format.md)
- [`bootloader.count`](bootloader.count.md)
