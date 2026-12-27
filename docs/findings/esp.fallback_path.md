# esp.fallback_path

<!-- finding-meta
{"id": "esp.fallback_path", "kind": "finding", "title": "Fallback loader check skipped", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "esp", "severities": ["error", "warning", "info"], "statuses": ["fail", "pass", "skip", "warn"], "remediation": "command", "risks": ["moderate"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.fallback_path/", "needs_review": false}
-->

Checks the firmware's default boot path, EFI/BOOT/BOOTX64.EFI (BOOTAA64.EFI on ARM). Firmware boots it when no NVRAM entry works. With Secure Boot on, it has to be shim, because a bare bootloader there has nothing to verify the distribution's kernel with.

## Facts

- Tool: `lamboot-diagnose`
- Category: `esp`
- Severities it can have: error, warning, info
- Statuses it can have: fail, pass, skip, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error/warning | fail/warn | `Fallback loader can't boot under Secure Boot` | `EFI/BOOT/BOOTX64.EFI is <what> and shim isn't in front of it, while Secure Boot is on. <why>` |
| warning | warn | `Fallback loader missing` | `EFI/BOOT/BOOTX64.EFI not present; firmware default-loader boot will not work.` |
| info | skip | `Fallback loader check skipped` | `can't read the ESP at <esp>` |
| info | pass | `Fallback loader is shim` | `EFI/BOOT/BOOTX64.EFI is shim (judged <evidence>). It hands over to the loader beside it, so the firmware's default boot works with Secure Boot on or off.` |
| info | pass | `<title>` | `EFI/BOOT/BOOTX64.EFI exists for removable-media boot (<kind>, judged <evidence>). <note>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan looks for the file with any of the usual spellings. Missing is a warning. When it exists, the scan names it by comparing its SHA-256 with the shim, systemd-boot, LamBoot, GRUB and rEFInd binaries on the ESP, or by finding shim's helper files (fbx64.efi, mmx64.efi) beside it. Shim is a pass. Anything else is a pass while Secure Boot is off or unreadable. With Secure Boot on and no shim, it's a warning, or an error if the file carries no signature at all.

## What to do

The tool's suggestions, by case:

- `Populate fallback path via bootloader reinstall.`
- `Put shim at the fallback path.`

```console
$ sudo lamboot-repair
$ sudo lamboot-repair --auto
```

Also useful:

```console
$ lamboot-repair --plan-only
```

The plan shows which shim the repair would copy. If several distribution shims are on the ESP and none matches the system's ID, the repair refuses and says so; choose the shim by hand then.

Risk the tool assigns to the fix: moderate.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Example output

```text
{"id":"esp.fallback_path","severity":"info","status":"pass","title":"Fallback loader is shim","message":"EFI/BOOT/BOOTX64.EFI is shim (judged by its bytes, identical to EFI/fedora/shimx64.efi). It hands over to the loader beside it, so the firmware's default boot works with Secure Boot on or off."}
```

From the Fedora 45 fixture built from a lab guest in setup mode.

## Related findings

- [`repair.fallback.missing`](repair.fallback.missing.md)
- [`repair.fallback.bare_lamboot`](repair.fallback.bare_lamboot.md)
- [`repair.fallback.cant_restore`](repair.fallback.cant_restore.md)
- [`esp.fallback.bootx64`](esp.fallback.bootx64.md)
- [`migrate.verify.fallback_path`](migrate.verify.fallback_path.md)
