# migrate.verify.kernels_present

<!-- finding-meta
{"id": "migrate.verify.kernels_present", "kind": "finding", "title": "Check 9: Kernel(s) present", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "verify", "severities": ["error", "warning", "info"], "statuses": ["fail", "pass", "skip"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.verify.kernels_present/", "needs_review": false}
-->

Check 9: The system must hold at least one kernel, as a vmlinuz file in /boot, as a file a boot entry on the ESP names (under <machine-id>/<version>/), or as a unified kernel image under EFI/Linux.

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
| error | fail | `Check 9: Boot entries name kernel files that aren't there` | `<KI_MISSING> boot entry/entries point at a kernel file that doesn't exist: <KI_MISSING>.` |
| error | fail | `Check 9: No kernels found` | `There is no vmlinuz-* file in /boot, no boot entry that names a kernel file, and no unified kernel image under EFI/Linux.` |
| warning | skip | `Check 9: Kernels not checked` | `/boot or the ESP can't be listed by this user, so the kernels weren't looked for.` |
| info | pass | `Check 9: Kernel(s) present` | `Found: <KI_VMLINUZ> vmlinuz file(s) in /boot, <KI_BLS> boot entry/entries with a kernel file, <KI_UKI> unified kernel image(s). One kernel can count in each.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

verify counts the three kinds on /boot and on the ESP. One or more is info. A boot entry that names a kernel file that isn't there, or none of the three, is an error. A /boot or ESP the user can't list is a skip.

## What to do

The tool's suggestions, by case:

- `Reinstall the kernel package, which rewrites its boot entry and kernel files.`
- `Run lamboot-migrate verify as root.`
- `Reinstall the kernel package.`

Reinstall the kernel package with your package manager, which rewrites its boot entry and kernel files.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`kernel.count`](kernel.count.md)
