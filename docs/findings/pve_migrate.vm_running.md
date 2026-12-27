# pve_migrate.vm_running

<!-- finding-meta
{"id": "pve_migrate.vm_running", "kind": "finding", "title": "VM <OPT_VMID> is running", "tool": "lamboot-pve-migrate", "tools": ["lamboot-pve-migrate"], "category": "power", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.9.1", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve_migrate.vm_running/", "needs_review": false}
-->

The VM is running. The migration steps change firmware and snapshot state, so the VM must be off.

## Facts

- Tool: `lamboot-pve-migrate`
- Category: `power`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `pve/tools/lamboot-pve-migrate`
- Since: 0.9.1

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `VM <OPT_VMID> is running` | `This operation changes firmware/snapshot state and needs the VM powered off. Power transitions are the operator's responsibility — shut the VM down, then re-run.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool asks Proxmox whether the VM is running. Running is critical. Power changes are your decision.

## What to do

The tool's suggestion: `Power the VM off, then re-run.`

```console
$ qm shutdown <OPT_VMID>
```

Also useful:

```console
$ qm shutdown 100
```

Shut the VM down, then run the step again (replace the id with yours):

## What the tool won't do for you

The tool never starts or stops a VM.

## Related findings

- [`pve.setup.vm_running`](pve.setup.vm_running.md)
