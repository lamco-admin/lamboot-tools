# migrate.to_uki.not_uefi

<!-- finding-meta
{"id": "migrate.to_uki.not_uefi", "kind": "finding", "title": "System is not booted in UEFI mode", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "firmware", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.to_uki.not_uefi/", "needs_review": false}
-->

`lamboot-migrate to-uki` needs a UEFI system, because a unified kernel image is started by UEFI firmware, and the system was booted in BIOS mode.

## Facts

- Tool: `lamboot-migrate`
- Category: `firmware`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `System is not booted in UEFI mode` | `A unified kernel image is started by UEFI firmware. Run 'lamboot-migrate to-uefi' first.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The command checks for /sys/firmware/efi before it does anything. Missing is critical, the exit code is 6, and nothing is changed.

## What to do

The tool's suggestion: `Run to-uefi first.`

```console
$ sudo lamboot-migrate to-uefi
```

Also useful:

```console
$ lamboot-migrate to-uefi --dry-run
```

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.to_lamboot.not_uefi`](migrate.to_lamboot.not_uefi.md)
- [`migrate.boot_mode.already_uefi`](migrate.boot_mode.already_uefi.md)
