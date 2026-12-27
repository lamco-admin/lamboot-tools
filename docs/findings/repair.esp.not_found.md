# repair.esp.not_found

<!-- finding-meta
{"id": "repair.esp.not_found", "kind": "finding", "title": "No ESP found on any disk", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_esp", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.esp.not_found/", "needs_review": false}
-->

No EFI System Partition exists on any disk, so there's nothing to repair.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_esp`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `No ESP found on any disk` | `Cannot repair without an ESP; use lamboot-migrate to-uefi to create one.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool looks for a mounted ESP and then for any partition with the ESP type GUID on the system's disks. If it finds neither on a system started in UEFI mode, the finding is critical. A system started in BIOS mode needs no ESP, so nothing is reported there.

## What to do

The tool's suggestion: `Create an ESP.`

```console
$ sudo lamboot-migrate to-uefi
```

Also useful:

```console
$ lamboot-migrate to-uefi --dry-run
```

Creating an ESP is part of a UEFI migration:

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`esp.not_found`](esp.not_found.md)
- [`esp.mounted`](esp.mounted.md)
- [`repair.offline.no_esp`](repair.offline.no_esp.md)
