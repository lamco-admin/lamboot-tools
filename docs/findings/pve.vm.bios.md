# pve.vm.bios

<!-- finding-meta
{"id": "pve.vm.bios", "kind": "finding", "title": "VM <OPT_VMID> firmware: <bios>", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_vm", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.vm.bios/", "needs_review": false}
-->

The firmware type of the VM, as Proxmox records it.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_vm`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `VM <OPT_VMID> firmware: <bios>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`check` reads the VM's bios setting with `qm config`. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`pve.vm.not_ovmf`](pve.vm.not_ovmf.md)
