# migrate.boot_mode.already_uefi

<!-- finding-meta
{"id": "migrate.boot_mode.already_uefi", "kind": "finding", "title": "System is already UEFI", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "firmware", "severities": ["info"], "statuses": ["pass"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.boot_mode.already_uefi/", "needs_review": false}
-->

The system already boots in UEFI mode, so there's no BIOS to UEFI conversion to do.

## Facts

- Tool: `lamboot-migrate`
- Category: `firmware`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `System is already UEFI` | `No BIOS→UEFI conversion needed; boot mode is UEFI.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The command found /sys/firmware/efi. Info.

## What to do

The tool's suggestion: `Run lamboot-migrate to-lamboot if you want to switch to LamBoot.`

```console
$ lamboot-migrate to-lamboot
```

Also useful:

```console
$ lamboot-migrate to-lamboot --dry-run
```

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.to_lamboot.not_uefi`](migrate.to_lamboot.not_uefi.md)
