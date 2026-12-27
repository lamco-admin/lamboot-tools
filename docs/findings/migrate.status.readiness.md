# migrate.status.readiness

<!-- finding-meta
{"id": "migrate.status.readiness", "kind": "finding", "title": "This system boots by BIOS", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "status", "severities": ["info"], "statuses": ["pass"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.status.readiness/", "needs_review": false}
-->

The system boots by BIOS, and its disk has an MBR partition table, or a GPT one without an EFI system partition.

## Facts

- Tool: `lamboot-migrate`
- Category: `status`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `This system boots by BIOS` | `The system boots by BIOS from <disk>. 'sudo lamboot-migrate preflight' runs every check of a conversion and changes nothing.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

status reads the boot mode, the table type and, on GPT, the partition types. It checks nothing of a conversion; preflight does.

## What to do

The tool's suggestion: `Run the checks of a conversion.`

```console
$ sudo lamboot-migrate preflight
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`migrate.boot_mode.already_uefi`](migrate.boot_mode.already_uefi.md)
- [`partition_table.type`](partition_table.type.md)
