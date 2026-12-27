# migrate.verify.boot_mode

<!-- finding-meta
{"id": "migrate.verify.boot_mode", "kind": "finding", "title": "Check 1: Boot mode is UEFI", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "verify", "severities": ["critical", "info"], "statuses": ["fail", "pass"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.verify.boot_mode/", "needs_review": false}
-->

Check 1 of 12 in `lamboot-migrate verify`: the system must be booted in UEFI mode.

## Facts

- Tool: `lamboot-migrate`
- Category: `verify`
- Severities it can have: critical, info
- Statuses it can have: fail, pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `Check 1: Boot mode is NOT UEFI` | `/sys/firmware/efi not present.` |
| info | pass | `Check 1: Boot mode is UEFI` | `/sys/firmware/efi exists.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

verify tests for /sys/firmware/efi. Present is info; absent is critical.

## What to do

The tool's suggestion: `Switch firmware from Legacy/CSM to UEFI.`

Switch the firmware from legacy/CSM to UEFI in its setup screen, then boot again. After a BIOS to UEFI migration the disk is ready for it.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Example output

```text
  ✓ Check 1: Boot mode is UEFI — /sys/firmware/efi exists.
```

From `lamboot-migrate verify` on a Fedora 45 guest fixture.

## Related findings

- [`boot_mode.uefi`](boot_mode.uefi.md)
- [`repair.boot_mode.bios`](repair.boot_mode.bios.md)
