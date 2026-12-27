# pve_migrate.run.in_progress

<!-- finding-meta
{"id": "pve_migrate.run.in_progress", "kind": "finding", "title": "VM <vmid> has a run in progress, at the <value> step", "tool": "lamboot-pve-migrate", "tools": ["lamboot-pve-migrate"], "category": "run", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve_migrate.run.in_progress/", "needs_review": false}
-->

`run` refused to start: the VM has a run in progress.

## Facts

- Tool: `lamboot-pve-migrate`
- Category: `run`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `pve/tools/lamboot-pve-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `VM <vmid> has a run in progress, at the <value> step` | `Continue it with: lamboot-pve-migrate run <vmid> --resume` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

A state file for this VM exists. `run` won't start a second run over it.

## What to do

```console
$ lamboot-pve-migrate run 100 --resume
```

Continue the run in progress:

## What the tool won't do for you

lamboot-pve-migrate acts only on the VM you name.

## Related findings

- [`pve_migrate.run.stopped`](pve_migrate.run.stopped.md)
