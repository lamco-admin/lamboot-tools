# repair.fallback.foreign

<!-- finding-meta
{"id": "repair.fallback.foreign", "kind": "finding", "title": "EFI/BOOT/BOOTX64.EFI is not shim", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_fallback", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.fallback.foreign/", "needs_review": false}
-->

The fallback loader is neither shim nor LamBoot. Under Secure Boot it isn't signed by a key the firmware trusts. With Secure Boot off and no shim, the firmware fallback boots something other than LamBoot.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_fallback`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `EFI/BOOT/BOOTX64.EFI is not shim` | `Secure Boot is on, and this loader (<prev>) is not signed by a key in db. Will restore shim as the fallback.` |
| warning | warn | `EFI/BOOT/BOOTX64.EFI is not LamBoot` | `Secure Boot is off and no shim is on the ESP; the firmware fallback starts <prev>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool compares the fallback's bytes with the loaders on the ESP. With Secure Boot on and a shim present, it plans to restore shim. With Secure Boot off, no shim and LamBoot's canonical binary present, it plans to replace the fallback with LamBoot.

## What to do

The tool's suggestions, by case:

- `Restore the fallback as shim.`
- `Replace the fallback with LamBoot.`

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
- [`repair.fallback.cant_restore`](repair.fallback.cant_restore.md)
