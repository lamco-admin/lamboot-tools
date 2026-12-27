# pve.status.integrated_vms

<!-- finding-meta
{"id": "pve.status.integrated_vms", "kind": "finding", "title": "<count> VM(s) set up for LamBoot", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_status", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.status.integrated_vms/", "needs_review": false}
-->

How many VMs on this node are set up for LamBoot.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_status`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `<count> VM(s) set up for LamBoot` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status` counts VMs whose `hookscript:` is LamBoot's (directly or chained) and whose `-fw_cfg` segment names that VM's own file.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-pve-setup changes a VM only when you run `setup` or `teardown` for that VM.

## Related findings

- [`fleet.status.integration`](fleet.status.integration.md)
