# fleet.audit.VMID.migration

<!-- finding-meta
{"id": "fleet.audit.VMID.migration", "kind": "family", "title": "VM <vmid> (<name>): <boot_mode>, <value>", "tool": "lamboot-pve-fleet", "tools": ["lamboot-pve-fleet"], "category": "fleet_audit", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/fleet.audit.VMID.migration/", "needs_review": false, "pattern": "fleet.audit.<vmid>.migration", "placeholder": "VMID", "instances": 0}
-->

This page covers a family of ids. In `fleet.audit.VMID.migration`, `VMID` is the Proxmox VM id.

One VM's row in the audit: its boot mode, firmware and whether it's ready to convert to UEFI.

## Facts

- Tool: `lamboot-pve-fleet`
- Category: `fleet_audit`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-fleet`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `VM <vmid> (<name>): <boot_mode>, <value>` | `<reason>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`audit` reads the VM's configuration once. A VM with `bios: ovmf` is UEFI. Any other is BIOS, and it's ready only when the storage of every disk can snapshot it, the storage has room for an ESP disk, the guest agent answers, the guest has lamboot-tools 0.10.0 or later and its `lamboot-migrate preflight --method C` passes. The reason says which check came first.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

`audit` reads only; the reason for a BIOS guest without an agent is `preflight needed`, not a failure.

## Related findings

- [`fleet.audit.summary`](fleet.audit.summary.md)
