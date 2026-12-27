# pve.vm.not_found

<!-- finding-meta
{"id": "pve.vm.not_found", "kind": "finding", "title": "VM <OPT_VMID> not found", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_vm", "severities": ["critical"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.vm.not_found/", "needs_review": false}
-->

The VM you named doesn't exist on this host.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_vm`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `VM <OPT_VMID> not found` | `qm status <OPT_VMID> reported that the VM does not exist.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`check` runs `qm status` for the VM id. A non-zero result is critical.

## What to do

Check the id with `qm list` on the Proxmox host.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`pve.vm.bios`](pve.vm.bios.md)
