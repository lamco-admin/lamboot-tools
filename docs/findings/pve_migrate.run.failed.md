# pve_migrate.run.failed

<!-- finding-meta
{"id": "pve_migrate.run.failed", "kind": "finding", "title": "VM <vmid>: the guest conversion failed (exit <grc>)", "tool": "lamboot-pve-migrate", "tools": ["lamboot-pve-migrate"], "category": "run", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve_migrate.run.failed/", "needs_review": false}
-->

A step of `run` failed: the guest conversion, or the check after the guest came back.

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
| error | fail | `VM <vmid>: the guest conversion failed (exit <grc>)` | `<why>` |
| error | fail | `VM <vmid>: lamboot-diagnose reports a problem in the converted guest (exit <vrc>)` | `<value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The guest command's exit status was not 0. The step stays recorded, and the VM's firmware settings are unchanged unless the failure was in the last check, in which case the snapshot is the way back.

## What to do

```console
$ lamboot-pve-migrate run 100 --resume
$ lamboot-pve-migrate rollback 100
```

Fix the cause, then continue, or return to the snapshot:

## What the tool won't do for you

lamboot-pve-migrate acts only on the VM you name.

## Related findings

- [`pve_migrate.run.stopped`](pve_migrate.run.stopped.md)
