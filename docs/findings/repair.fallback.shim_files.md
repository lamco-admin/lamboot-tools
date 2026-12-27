# repair.fallback.shim_files

<!-- finding-meta
{"id": "repair.fallback.shim_files", "kind": "finding", "title": "The fallback shim has no second stage beside it", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_fallback", "severities": ["warning"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.fallback.shim_files/", "needs_review": false}
-->

The fallback is shim, and EFI/BOOT holds neither the second stage it starts nor a fallback loader (fbx64.efi), so shim can't start anything.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_fallback`
- Severities it can have: warning
- Statuses it can have: fail
- Emitted from: `tools/lamboot-repair`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | fail | `The fallback shim has no second stage beside it` | `EFI/BOOT/BOOTX64.EFI is shim but <stage> isn't in EFI/BOOT, so it can't start anything.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool identifies the file as shim and looks in EFI/BOOT for the second stage shim needs and for a fallback loader. A fallback loader is the distribution's normal layout (stock Fedora), so only when both are missing is the finding a warning, and the plan copies the files.

## What to do

The tool's suggestion: `Copy the files shim needs.`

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
- [`repair.fallback.missing`](repair.fallback.missing.md)
