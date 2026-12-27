# migrate.conversion.secure_boot_off

<!-- finding-meta
{"id": "migrate.conversion.secure_boot_off", "kind": "finding", "title": "Secure Boot must stay off", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "to-uefi", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.conversion.secure_boot_off/", "needs_review": false}
-->

Secure Boot has to stay off after the firmware switch of this converted system.

## Facts

- Tool: `lamboot-migrate`
- Category: `to-uefi`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Secure Boot must stay off` | `<text>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The fallback path got GRUB without shim, because the system's EFI directory has no signed shim with a signed GRUB beside it. Warning.

## What to do

Leave Secure Boot off, or install the distribution's signed shim and GRUB packages before converting.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
