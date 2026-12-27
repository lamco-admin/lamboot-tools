# migrate.to_uki.installed

<!-- finding-meta
{"id": "migrate.to_uki.installed", "kind": "finding", "title": "The unified kernel image is on the ESP and verified", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "to_uki", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.to_uki.installed/", "needs_review": false}
-->

`lamboot-migrate to-uki` had lamboot-uki-build place a unified kernel image for a kernel, and the image is on the ESP under EFI/Linux.

## Facts

- Tool: `lamboot-migrate`
- Category: `to_uki`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `The unified kernel image is on the ESP and verified` | `<f> is signed with <cert>.` |
| info | pass | `The unified kernel image is on the ESP` | `<f> was placed by lamboot-uki-build and is not signed by this run (no --key and --cert, and none in /etc/lamboot/uki-build.conf). A system that enforces Secure Boot refuses an unsigned image.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

After lamboot-uki-build install succeeds, the tool compares the images under EFI/Linux with what was there before. For each new or changed image it runs lamboot-uki-build verify with the certificate you named (the finding says verified), or, when no key and certificate were given, inspects it and says the run didn't sign it. The finding is info.

## What to do

```console
$ sudo lamboot-migrate rollback --backup-dir DIR
```

With LamBoot, systemd-boot or rEFInd, restart and pick the image from the boot menu; GRUB doesn't list it. The boot entries in use are untouched, so they stay as the fallback. To undo the run:

## What the tool won't do for you

`to-uki` changes no boot entry and writes no firmware variable. It saves and verifies the ESP before it places anything.

## Related findings

- [`migrate.to_uki.unverified`](migrate.to_uki.unverified.md)
- [`migrate.to_uki.hook`](migrate.to_uki.hook.md)
- [`migrate.to_uki.not_started`](migrate.to_uki.not_started.md)
- [`migrate.to_uki.not_default`](migrate.to_uki.not_default.md)
- [`migrate.to_uki.not_uefi`](migrate.to_uki.not_uefi.md)
