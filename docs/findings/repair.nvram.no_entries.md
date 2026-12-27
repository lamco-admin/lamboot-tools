# repair.nvram.no_entries

<!-- finding-meta
{"id": "repair.nvram.no_entries", "kind": "finding", "title": "No UEFI boot entries in NVRAM", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_nvram", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.nvram.no_entries/", "needs_review": false}
-->

The firmware has no boot entries at all.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_nvram`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `No UEFI boot entries in NVRAM` | `<can>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool counts the Boot#### variables with efibootmgr. Zero is an error, and when it can find the ESP's disk and partition number it plans to create a LamBoot entry on them.

## What to do

```console
$ lamboot-repair --plan-only
$ lamboot-repair --auto
```

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`boot_entries.count`](boot_entries.count.md)
- [`repair.nvram.lamboot_entry`](repair.nvram.lamboot_entry.md)
