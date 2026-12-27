# pve_migrate.preflight.slot

<!-- finding-meta
{"id": "pve_migrate.preflight.slot", "kind": "finding", "title": "The ESP disk would be <slot>", "tool": "lamboot-pve-migrate", "tools": ["lamboot-pve-migrate"], "category": "preflight", "severities": ["error", "info"], "statuses": ["fail", "pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve_migrate.preflight.slot/", "needs_review": false}
-->

The scsi slot the ESP disk would take, or that none is free.

## Facts

- Tool: `lamboot-pve-migrate`
- Category: `preflight`
- Severities it can have: error, info
- Statuses it can have: fail, pass
- Emitted from: `pve/tools/lamboot-pve-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `VM <vmid> couldn't boot under UEFI: <unreadable>` |  |
| info | pass | `The ESP disk would be <slot>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

UEFI firmware in Proxmox VE reads a SCSI disk only behind virtio-scsi or pvscsi, on scsi0 to scsi7. The ESP disk takes the highest free slot there, and an occupied slot is never replaced. An lsi or megasas controller, a boot disk on scsi8 or higher, or no free slot is a blocker.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-pve-migrate acts only on the VM you name.

## Related findings

- [`pve_migrate.preflight.agent`](pve_migrate.preflight.agent.md)
