# repair.offline.lamboot_residue

<!-- finding-meta
{"id": "repair.offline.lamboot_residue", "kind": "finding", "title": "LamBoot install tree present but binary missing", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_lamboot", "severities": ["warning"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.offline.lamboot_residue/", "needs_review": false}
-->

EFI/LamBoot holds files but no lambootx64.efi. That's what a partial removal leaves.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_lamboot`
- Severities it can have: warning
- Statuses it can have: fail
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | fail | `LamBoot install tree present but binary missing` | `Found <residue_items> under \EFI\LamBoot\ with no lambootx64.efi. Indicates a partial --remove from before lamboot-install commit 75abd06, or an interrupted install.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool lists what is under EFI/LamBoot on the ESP when the main binary is absent. Any item makes the finding a warning.

## What to do

The tool's suggestion: `Reinstall or fully clean up.`

```console
$ sudo lamboot-install --remove --force
```

Reinstall LamBoot, or remove the leftovers completely with the installer:

The tool's remediation text says: `sudo lamboot-install --signed (or) sudo lamboot-install --remove --force`

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`repair.nvram.lamboot_entry`](repair.nvram.lamboot_entry.md)
- [`esp.deploy.complete`](esp.deploy.complete.md)
