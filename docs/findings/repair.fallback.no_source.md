# repair.fallback.no_source

<!-- finding-meta
{"id": "repair.fallback.no_source", "kind": "finding", "title": "Fallback loader missing; no existing bootloader to copy from", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_fallback", "severities": ["warning"], "statuses": ["skip"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.fallback.no_source/", "needs_review": false}
-->

The fallback loader is missing and no bootloader on the ESP can be copied to it.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_fallback`
- Severities it can have: warning
- Statuses it can have: skip
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | skip | `Fallback loader missing; no existing bootloader to copy from` | `Install a bootloader (LamBoot / GRUB / sd-boot / rEFInd) first.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool looked for shim, LamBoot, GRUB, systemd-boot and rEFInd on the ESP. With none, it reports a warning skip.

## What to do

Install a bootloader first, then run the repair again.

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`repair.fallback.missing`](repair.fallback.missing.md)
