# repair.fallback.missing

<!-- finding-meta
{"id": "repair.fallback.missing", "kind": "finding", "title": "Fallback loader EFI/BOOT/BOOTX64.EFI missing", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_fallback", "severities": ["warning"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.fallback.missing/", "needs_review": false}
-->

EFI/BOOT/BOOTX64.EFI doesn't exist, so firmware has no default loader to try.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_fallback`
- Severities it can have: warning
- Statuses it can have: fail
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | fail | `Fallback loader EFI/BOOT/BOOTX64.EFI missing` | `Will restore it as shim from <value> with its second stage and MokManager.` |
| warning | fail | `Fallback loader EFI/BOOT/BOOTX64.EFI missing` | `Secure Boot is off and there is no shim; will copy from <value>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool looks for the file in the ESP's EFI/BOOT directory. If shim is on the ESP it plans to restore the fallback as shim with its second stage and MokManager. If Secure Boot is off and there's no shim it plans to copy an existing bootloader.

## What to do

The tool's suggestions, by case:

- `Restore the fallback as shim.`
- `Install fallback from existing bootloader.`

```console
$ sudo lamboot-repair --auto
```

Also useful:

```console
$ lamboot-repair --plan-only
```

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`esp.fallback_path`](esp.fallback_path.md)
- [`esp.fallback.bootx64`](esp.fallback.bootx64.md)
- [`repair.fallback.no_source`](repair.fallback.no_source.md)
- [`repair.fallback.shim_files`](repair.fallback.shim_files.md)
