# fleet.vm.VMID.integration

<!-- finding-meta
{"id": "fleet.vm.VMID.integration", "kind": "family", "title": "VM <vmid> (<name>): <state>", "tool": "lamboot-pve-fleet", "tools": ["lamboot-pve-fleet"], "category": "fleet_vm", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/fleet.vm.VMID.integration/", "needs_review": false, "pattern": "fleet.vm.<vmid>.integration", "placeholder": "VMID", "instances": 0}
-->

This page covers a family of ids. In `fleet.vm.VMID.integration`, `VMID` is the Proxmox VM id.

One VM's integration state and role in the inventory.

## Facts

- Tool: `lamboot-pve-fleet`
- Category: `fleet_vm`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-fleet`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `VM <vmid> (<name>): <state>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`inventory` emits one info finding per VM with its state: full, partial, not set up or not applicable.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-pve-fleet changes a VM only when you run a subcommand that sets one up.

## Related findings

- [`fleet.inventory.summary`](fleet.inventory.summary.md)
