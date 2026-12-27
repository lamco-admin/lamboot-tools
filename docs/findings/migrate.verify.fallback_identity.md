# migrate.verify.fallback_identity

<!-- finding-meta
{"id": "migrate.verify.fallback_identity", "kind": "finding", "title": "Check 12: Fallback identity not checked", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "verify", "severities": ["warning", "info"], "statuses": ["fail", "pass", "skip"], "remediation": "command", "risks": [], "since": "0.9.1", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.verify.fallback_identity/", "needs_review": false}
-->

Check 12: the file at EFI/BOOT/BOOTX64.EFI must be one of the loaders installed on the ESP, not a stale or foreign copy.

## Facts

- Tool: `lamboot-migrate`
- Category: `verify`
- Severities it can have: warning, info
- Statuses it can have: fail, pass, skip
- Emitted from: `tools/lamboot-migrate`
- Since: 0.9.1

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning/info | skip | `Check 12: Fallback identity not checked` | `The ESP isn't readable by this user, or isn't mounted.` |
| warning | fail | `Check 12: Fallback is NOT an installed loader` | `\EFI\BOOT\BOOTX64.EFI matches none of the installed loaders (<candidates> compared); the firmware fallback may boot a stale or foreign binary. By its content it is: <kind>.` |
| info | skip | `Check 12: Fallback identity not applicable` | `No fallback path or no primary loader to compare against.` |
| info | pass | `Check 12: Fallback is an installed loader` | `\EFI\BOOT\BOOTX64.EFI is byte-identical to <cand><VERIFY_ESP>/}.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

verify compares the SHA-256 of the fallback with the installed loaders. A match is info. No match is a warning. If there's no fallback or nothing to compare with, or the ESP can't be read, it's a skip.

## What to do

The tool's suggestions, by case:

- `Run lamboot-migrate verify as root.`
- `Re-run to-uefi to repopulate the fallback.`

```console
$ sudo lamboot-migrate to-uefi
```

Also useful:

```console
$ lamboot-migrate to-uefi --dry-run
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Example output

```text
  ✓ Check 12: Fallback is an installed loader — \EFI\BOOT\BOOTX64.EFI is byte-identical to EFI/fedora/shimx64.efi.
```

From `lamboot-migrate verify` on a Fedora 45 guest fixture.

## Related findings

- [`esp.fallback_path`](esp.fallback_path.md)
- [`migrate.verify.fallback_path`](migrate.verify.fallback_path.md)
