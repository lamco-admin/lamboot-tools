# migrate.verify.efibootmgr

<!-- finding-meta
{"id": "migrate.verify.efibootmgr", "kind": "finding", "title": "Check 5: efibootmgr not available", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "verify", "severities": ["error", "warning", "info"], "statuses": ["fail", "pass", "skip"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.verify.efibootmgr/", "needs_review": false}
-->

Check 5: the firmware must have a UEFI boot entry, and the one a conversion left to you.

## Facts

- Tool: `lamboot-migrate`
- Category: `verify`
- Severities it can have: error, warning, info
- Statuses it can have: fail, pass, skip
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Check 5: The conversion's UEFI boot entry is missing` | `The entry for <value> isn't in the firmware, so the system starts from the fallback loader. <value>` |
| error | fail | `Check 5: No UEFI boot entries` | `efibootmgr shows 0 entries.` |
| warning | skip | `Check 5: efibootmgr not available` | `efibootmgr isn't installed, so the UEFI boot entries can't be read.` |
| warning | skip | `Check 5: Boot entries unreadable` | `efibootmgr failed, so the UEFI boot entries can't be read.` |
| info | pass | `Check 5: UEFI boot entries present` | `<entries> entry/entries in NVRAM.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

verify runs efibootmgr and counts the entries. One or more is info. Zero is an error. After a conversion run under BIOS, no entry that starts the installed loader or LamBoot is an error too, because the firmware's own entries don't count: the finding gives the command that makes it. A missing efibootmgr, or one that fails (usually for lack of root), is a warning skip.

## What to do

The tool's suggestions, by case:

- `Install efibootmgr.`
- `Run lamboot-migrate verify as root.`
- `Make the boot entry.`
- `Create a boot entry by reinstalling the bootloader.`

```console
$ lamboot-repair --plan-only
```

Install efibootmgr or run verify as root, as the message says.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Example output

```text
  ✓ Check 5: UEFI boot entries present — 1 entry/entries in NVRAM.
```

From `lamboot-migrate verify` on a Fedora 45 guest fixture.

## Related findings

- [`boot_entries.count`](boot_entries.count.md)
- [`repair.nvram.no_entries`](repair.nvram.no_entries.md)
