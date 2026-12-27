# repair.boot_mode.bios

<!-- finding-meta
{"id": "repair.boot_mode.bios", "kind": "finding", "title": "System is in BIOS mode, not UEFI", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair", "severities": ["info"], "statuses": ["skip"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.boot_mode.bios/", "needs_review": false}
-->

The system booted in BIOS mode, so lamboot-repair can't read or change UEFI NVRAM. ESP-level repairs are still possible; the NVRAM steps are skipped.

## Facts

- Tool: `lamboot-repair`
- Category: `repair`
- Severities it can have: info
- Statuses it can have: skip
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `System is in BIOS mode, not UEFI` | `There are no UEFI boot entries to repair. An ESP, where there is one, is still checked.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

lamboot-repair checks whether /sys/firmware/efi exists. If it doesn't, the finding is information, and a run that finds nothing else exits 3.

## What to do

The tool's suggestion: `Convert BIOS to UEFI.`

```console
$ sudo lamboot-migrate to-uefi
```

Also useful:

```console
$ lamboot-migrate to-uefi --dry-run
```

Moving the system to UEFI is a migration. Read the plan first:

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`boot_mode.uefi`](boot_mode.uefi.md)
- [`migrate.to_lamboot.not_uefi`](migrate.to_lamboot.not_uefi.md)
