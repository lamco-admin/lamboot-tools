# pve.setup.vm_running

<!-- finding-meta
{"id": "pve.setup.vm_running", "kind": "finding", "title": "VM <OPT_VMID> is running", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_setup", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.setup.vm_running/", "needs_review": false}
-->

`setup` refused: the VM is running, and `qm set` on a running VM doesn't affect the current boot.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_setup`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `VM <OPT_VMID> is running` | `A config change to a running VM doesn't affect this boot. Use --running-ok if that's intended; this tool never stops a VM.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`setup` asks whether the VM is running. Running is an error unless you pass --running-ok.

## What to do

The tool's suggestion: `Power the VM off yourself, or re-run with --running-ok.`

```console
$ lamboot-pve-setup setup <OPT_VMID> --running-ok
```

Also useful:

```console
$ lamboot-pve-setup setup 100 --running-ok
```

Stop the VM, or accept that the change applies from the next start:

## What the tool won't do for you

The tool never starts or stops a VM. Power changes stay with you.

## Related findings

- [`pve_migrate.vm_running`](pve_migrate.vm_running.md)
