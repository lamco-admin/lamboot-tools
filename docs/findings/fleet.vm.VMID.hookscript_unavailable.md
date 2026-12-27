# fleet.vm.VMID.hookscript_unavailable

<!-- finding-meta
{"id": "fleet.vm.VMID.hookscript_unavailable", "kind": "family", "title": "VM <vmid>: the hookscript <value> doesn't exist on this node, so the VM won't start here", "tool": "lamboot-pve-fleet", "tools": ["lamboot-pve-fleet"], "category": "fleet_vm", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/fleet.vm.VMID.hookscript_unavailable/", "needs_review": false, "pattern": "fleet.vm.<vmid>.hookscript_unavailable", "placeholder": "VMID", "instances": 0}
-->

This page covers a family of ids. In `fleet.vm.VMID.hookscript_unavailable`, `VMID` is the Proxmox VM id.

`inventory` found a VM whose hookscript volume doesn't exist on this node, so the VM won't start here.

## Facts

- Tool: `lamboot-pve-fleet`
- Category: `fleet_vm`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `pve/tools/lamboot-pve-fleet`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `VM <vmid>: the hookscript <value> doesn't exist on this node, so the VM won't start here` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`inventory` runs the same volume check as `check` for each VM and warns when it fails. The VM counts as partly set up.

## What to do

Install the hookscript on this node's snippets storage, or move the VM.

## What the tool won't do for you

`inventory` reads only.

## Related findings

- [`pve.integration.hookscript_unavailable`](pve.integration.hookscript_unavailable.md)
- [`fleet.vm.VMID.integration`](fleet.vm.VMID.integration.md)
