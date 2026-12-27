# pve_migrate.run.done

<!-- finding-meta
{"id": "pve_migrate.run.done", "kind": "finding", "title": "VM <vmid> converted to UEFI and verified", "tool": "lamboot-pve-migrate", "tools": ["lamboot-pve-migrate"], "category": "run", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve_migrate.run.done/", "needs_review": false}
-->

`run` finished: the VM is converted and `lamboot-diagnose` passes in it.

## Facts

- Tool: `lamboot-pve-migrate`
- Category: `run`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `VM <vmid> converted to UEFI and verified` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The last step ran the diagnosis through the guest agent and it exited 0. The state file is kept as `<vmid>.done.json`.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-pve-migrate acts only on the VM you name.

## Related findings

- [`pve_migrate.run.stopped`](pve_migrate.run.stopped.md)
