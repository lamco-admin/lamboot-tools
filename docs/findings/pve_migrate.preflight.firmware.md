# pve_migrate.preflight.firmware

<!-- finding-meta
{"id": "pve_migrate.preflight.firmware", "kind": "finding", "title": "VM <vmid> already boots UEFI (OVMF)", "tool": "lamboot-pve-migrate", "tools": ["lamboot-pve-migrate"], "category": "preflight", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve_migrate.preflight.firmware/", "needs_review": false}
-->

The VM's firmware: SeaBIOS (the VM can be converted) or already UEFI (nothing to do, exit 3).

## Facts

- Tool: `lamboot-pve-migrate`
- Category: `preflight`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `VM <vmid> already boots UEFI (OVMF)` | `There is nothing to convert.` |
| info | pass | `VM <vmid> boots SeaBIOS` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`preflight` reads `bios:` in the current settings.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-pve-migrate acts only on the VM you name.

## Related findings

- [`pve_migrate.preflight.snapshot_storage`](pve_migrate.preflight.snapshot_storage.md)
