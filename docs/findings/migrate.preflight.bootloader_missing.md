# migrate.preflight.bootloader_missing

<!-- finding-meta
{"id": "migrate.preflight.bootloader_missing", "kind": "finding", "title": "The loader asked for can't be installed", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.bootloader_missing/", "needs_review": false}
-->

The loader that --bootloader names can't be installed in the system being converted.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `The loader asked for can't be installed` | `--bootloader <OPT_BOOTLOADER> needs: <lacking>. <how>. Nothing was changed.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

lamboot needs lamboot-install and the binary EFI/LamBoot/lambootx64.efi; systemd-boot needs bootctl and systemd-bootx64.efi; GRUB on alpine isn't installed by this tool. Refused before anything is written. Error.

## What to do

Install what the finding names in the system being converted, or choose another --bootloader.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
