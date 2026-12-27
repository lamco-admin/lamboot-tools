# repair.fallback.bare_lamboot

<!-- finding-meta
{"id": "repair.fallback.bare_lamboot", "kind": "finding", "title": "EFI/BOOT/BOOTX64.EFI is a bare LamBoot", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_fallback", "severities": ["warning"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.fallback.bare_lamboot/", "needs_review": false}
-->

The fallback is LamBoot itself, but Secure Boot is on or a shim is on the ESP. Firmware can't start a bare LamBoot there, so the fallback boot fails.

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
| warning | fail | `EFI/BOOT/BOOTX64.EFI is a bare LamBoot` | `Under Secure Boot, or with a shim on the ESP, the firmware can't start LamBoot without shim and refuses the kernel. Will restore shim as the fallback.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool identifies the file as LamBoot by its bytes and reads the Secure Boot state. With a shim available it plans to restore the fallback as shim.

## What to do

The tool's suggestion: `Restore the fallback as shim.`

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
