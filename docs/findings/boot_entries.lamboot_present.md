# boot_entries.lamboot_present

<!-- finding-meta
{"id": "boot_entries.lamboot_present", "kind": "finding", "title": "LamBoot boot entry present", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "boot_entries", "severities": ["warning", "info"], "statuses": ["fail", "pass", "skip", "warn"], "remediation": "command", "risks": ["moderate"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/boot_entries.lamboot_present/", "needs_review": false}
-->

Whether anything starts the LamBoot on the ESP. After a firmware reset the files can be there with no boot entry for them.

## Facts

- Tool: `lamboot-diagnose`
- Category: `boot_entries`
- Severities it can have: warning, info
- Statuses it can have: fail, pass, skip, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | fail | `NVRAM has no Boot entry for LamBoot, and Secure Boot would refuse it` | `LamBoot is on the ESP, but no boot entry starts it, and it can't start until its certificate is enrolled. lamboot-repair makes the entry behind what boots today. <value>` |
| warning | fail | `NVRAM has no Boot entry for LamBoot` | `LamBoot is on the ESP, but no boot entry starts it.` |
| warning | warn | `LamBoot isn't the first boot entry: Secure Boot would refuse it` | `<value>` |
| warning | fail | `LamBoot's boot entry isn't first in BootOrder` | `An earlier repair held its first place back while Secure Boot would have refused LamBoot.` |
| info | pass | `LamBoot boot entry present` |  |
| info | skip | `LamBoot boot entry not checked` | `can't read the ESP at <DIAG_ESP_MOUNT>` |
| info | pass | `NVRAM has no Boot entry for LamBoot; the fallback loader starts it` | `EFI/BOOT/BOOTX64.EFI is LamBoot itself and no other loader comes first in BootOrder.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

With LamBoot on the ESP the scan asks what lamboot-repair asks: does an entry start it, by its label or a loader path in EFI/LamBoot, on this ESP. Without one it is fine only where the fallback loader is LamBoot itself, no other loader comes first and Secure Boot is off; otherwise it is a warning, which names the certificate enrollment when Secure Boot would refuse LamBoot. It also warns when an earlier repair held LamBoot's first place back and it is still not first. Without LamBoot on the ESP, an entry with lamboot in its text is reported and nothing else.

## What to do

The tool's suggestions, by case:

- `Enroll LamBoot's certificate, then run lamboot-repair.`
- `Create a LamBoot NVRAM entry.`
- `Move LamBoot to head of BootOrder.`

```console
$ sudo mokutil --import <DIAG_ESP_MOUNT>/EFI/LamBoot/db.der
$ sudo lamboot-repair --auto
```

Risk the tool assigns to the fix: moderate.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`repair.nvram.lamboot_entry`](repair.nvram.lamboot_entry.md)
