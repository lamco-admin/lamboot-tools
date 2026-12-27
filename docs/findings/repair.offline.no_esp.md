# repair.offline.no_esp

<!-- finding-meta
{"id": "repair.offline.no_esp", "kind": "finding", "title": "No ESP detected on offline disk", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_esp", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.offline.no_esp/", "needs_review": false}
-->

On the disk you named with --offline, no ESP was found. The layout may not be UEFI, or the partition table is damaged.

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
| critical | fail | `No ESP detected on offline disk` | `Disk layout may be non-UEFI or corrupted.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool looks for the ESP among the offline disk's partitions. None is critical.

## What to do

The tool's suggestion: `Inspect with lamboot-esp inventory.`

```console
$ sudo lamboot-esp inventory --offline <disk>
```

Also useful:

```console
$ lamboot-esp inventory --offline /dev/DISK
```

Replace DISK with the disk you passed to --offline.

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`repair.esp.not_found`](repair.esp.not_found.md)
- [`esp.not_found`](esp.not_found.md)
