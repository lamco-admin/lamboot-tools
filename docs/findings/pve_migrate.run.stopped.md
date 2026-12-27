# pve_migrate.run.stopped

<!-- finding-meta
{"id": "pve_migrate.run.stopped", "kind": "finding", "title": "VM <vmid>: stopped before the <step> step", "tool": "lamboot-pve-migrate", "tools": ["lamboot-pve-migrate"], "category": "run", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve_migrate.run.stopped/", "needs_review": false}
-->

`run` stopped at a step that needs you, and printed what to do. This isn't an error.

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
| info | pass | `VM <vmid>: stopped before the <step> step` | `<text>` |
| info | pass | `VM <vmid>: stopped before any change` | `Start the guest yourself with: qm start <vmid>, then run the same command again.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

At a power change, or where the guest agent doesn't answer, `run` records the step in the VM's state file and exits 2. Without `--manage-power` it never starts or stops a VM.

## What to do

```console
$ lamboot-pve-migrate run 100 --resume
```

Do what it printed, then continue:

## What the tool won't do for you

`run` stops a VM only with `--manage-power`, after the word `power-VMID` is typed.

## Related findings

- [`pve_migrate.run.done`](pve_migrate.run.done.md)
- [`pve_migrate.run.in_progress`](pve_migrate.run.in_progress.md)
