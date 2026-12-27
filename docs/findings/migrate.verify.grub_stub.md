# migrate.verify.grub_stub

<!-- finding-meta
{"id": "migrate.verify.grub_stub", "kind": "finding", "title": "The ESP's grub.cfg names another filesystem than /boot", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "verify", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.verify.grub_stub/", "needs_review": false}
-->

The grub.cfg on the ESP searches for a filesystem that /boot isn't on, so GRUB would stop at a grub> prompt under UEFI.

## Facts

- Tool: `lamboot-migrate`
- Category: `verify`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `The ESP's grub.cfg names another filesystem than /boot` | `<why>, so GRUB would stop at a grub> prompt under UEFI.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

verify compares the filesystem UUIDs the ESP's grub.cfg searches for with the UUID of the filesystem that holds /boot. It reports only a difference; a file without such a search, or a UUID that can't be read, is not judged.

## What to do

The tool's suggestion: `Reinstall the distribution's GRUB packages, or correct the UUID in <stub>.`

Reinstall the distribution's GRUB packages, or correct the UUID in the file the finding names.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Example output

```text
/boot/efi/EFI/fedora/grub.cfg searches for the filesystem 11111111-1111-1111-1111-111111111111, but /boot is on 89fe429f-4cd8-491c-b879-829f5e850af9, so GRUB would stop at a grub> prompt under UEFI.
```

From `lamboot-migrate verify` on a test fixture.

## Related findings

- [`migrate.verify.fstab_uuid`](migrate.verify.fstab_uuid.md)
