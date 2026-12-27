# pve.integration.hookscript_unavailable

<!-- finding-meta
{"id": "pve.integration.hookscript_unavailable", "kind": "finding", "title": "The hookscript <value> doesn't exist on this node", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_integration", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.integration.hookscript_unavailable/", "needs_review": false}
-->

The VM's hookscript names a snippets volume that doesn't exist on this node, so Proxmox will refuse to start the VM here.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_integration`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `The hookscript <value> doesn't exist on this node` | `Proxmox refuses to start the VM here (script ... does not exist). An offline migration doesn't check for it.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`check` resolves the hookscript's volume id with `pvesm path` and looks for the file. A volume the node can't resolve, or a file that isn't there, is a failure. An offline migration doesn't check for it, so a VM can move to a node that lacks the file.

## What to do

The tool's suggestion: `Copy the hookscript to this node's snippets storage (pvesm status --content snippets lists them).`

Copy the hookscript to the same storage name on this node, with mode 0755, or move the VM back.

## What the tool won't do for you

The tool doesn't copy files between nodes.

## Related findings

- [`pve.integration.hookscript_attached`](pve.integration.hookscript_attached.md)
- [`fleet.vm.VMID.hookscript_unavailable`](fleet.vm.VMID.hookscript_unavailable.md)
