# migrate.verify.fallback_path

<!-- finding-meta
{"id": "migrate.verify.fallback_path", "kind": "finding", "title": "Check 6: Fallback path not checked", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "verify", "severities": ["warning", "info"], "statuses": ["fail", "pass", "skip"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.verify.fallback_path/", "needs_review": false}
-->

Check 6: EFI/BOOT/BOOTX64.EFI must exist, so removable-media and default-path boot work.

## Facts

- Tool: `lamboot-migrate`
- Category: `verify`
- Severities it can have: warning, info
- Statuses it can have: fail, pass, skip
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning/info | skip | `Check 6: Fallback path not checked` | `The ESP isn't readable by this user, or isn't mounted.` |
| warning | fail | `Check 6: Fallback path missing` | `<VERIFY_ESP>/EFI/BOOT/BOOTX64.EFI not present (removable/portable boot will not work).` |
| info | pass | `Check 6: Fallback path present` | `<VERIFY_ESP>/EFI/BOOT/BOOTX64.EFI exists.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

verify looks for the file on the ESP. Present is info. Missing is a warning. If the ESP can't be read, or isn't mounted, the check is a skip.

## What to do

The tool's suggestions, by case:

- `Run lamboot-migrate verify as root.`
- `Run to-uefi, which populates the fallback path.`

```console
$ sudo lamboot-migrate to-uefi
```

Also useful:

```console
$ lamboot-migrate to-uefi --dry-run
$ lamboot-repair --plan-only
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Example output

```text
  ✓ Check 6: Fallback path present — /boot/efi/EFI/BOOT/BOOTX64.EFI exists.
```

From `lamboot-migrate verify` on a Fedora 45 guest fixture.

## Related findings

- [`esp.fallback_path`](esp.fallback_path.md)
- [`esp.fallback.bootx64`](esp.fallback.bootx64.md)
- [`migrate.verify.fallback_identity`](migrate.verify.fallback_identity.md)
