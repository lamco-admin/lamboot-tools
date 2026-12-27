# repair.offline.fallback_missing

<!-- finding-meta
{"id": "repair.offline.fallback_missing", "kind": "finding", "title": "Offline ESP missing fallback loader", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_fallback", "severities": ["warning"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.offline.fallback_missing/", "needs_review": false}
-->

The ESP of the offline disk has no EFI/BOOT/BOOTX64.EFI, so firmware can't boot it from removable media or without an explicit entry.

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
| warning | fail | `Offline ESP missing fallback loader` | `No \EFI\BOOT\BOOTX64.EFI present. Firmware will not boot from removable media without an explicit NVRAM entry.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool looks in EFI/BOOT on the offline ESP, ignoring case. Missing is a warning.

## What to do

The tool's suggestion: `Reinstall bootloader (LamBoot or distro).`

```console
$ sudo lamboot-install --signed (after booting recovery media)
```

Reinstall LamBoot or the distribution's bootloader into the offline ESP.

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`repair.fallback.missing`](repair.fallback.missing.md)
- [`esp.fallback_path`](esp.fallback_path.md)
