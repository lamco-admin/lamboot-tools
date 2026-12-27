# pve_migrate.finalize.done

<!-- finding-meta
{"id": "pve_migrate.finalize.done", "kind": "finding", "title": "VM <OPT_VMID> finalized (boot=<disk>, fallback=<seeded>)", "tool": "lamboot-pve-migrate", "tools": ["lamboot-pve-migrate"], "category": "finalize", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "manual", "risks": [], "since": "0.9.1", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve_migrate.finalize.done/", "needs_review": false}
-->

The VM was finalized: boot order set and the fallback boot entry seeded when the efidisk had none. For Method C it is also where bios=ovmf and the efidisk are set. Start the VM yourself and run lamboot-migrate verify inside it.

## Facts

- Tool: `lamboot-pve-migrate`
- Category: `finalize`
- Severities it can have: warning, info
- Statuses it can have: pass, warn
- Emitted from: `pve/tools/lamboot-pve-migrate`
- Since: 0.9.1

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info/warning | pass/warn | `VM <OPT_VMID> finalized (boot=<disk>, fallback=<seeded>)` | `Power the VM on to boot the converted system; then run 'sudo lamboot-migrate verify' inside it.` |
| info/warning | pass/warn | `VM <OPT_VMID> finalized (Method C, boot order <order>, fallback=<seeded>)` | `<next>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`finalize-uefi` finished its changes. Info.

## What to do

```console
$ sudo lamboot-migrate verify
```

Inside the guest:

## What the tool won't do for you

lamboot-pve-migrate acts only on the VM you name.

## Related findings

- [`pve_migrate.prep.done`](pve_migrate.prep.done.md)
- [`migrate.verify.boot_mode`](migrate.verify.boot_mode.md)
