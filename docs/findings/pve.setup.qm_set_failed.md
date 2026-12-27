# pve.setup.qm_set_failed

<!-- finding-meta
{"id": "pve.setup.qm_set_failed", "kind": "finding", "title": "qm set failed on VM <OPT_VMID>", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_setup", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.setup.qm_set_failed/", "needs_review": false}
-->

`setup` couldn't change the VM: its one `qm set` call failed, so nothing was changed.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_setup`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `qm set failed on VM <OPT_VMID>` | `<value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`setup` runs a single `qm set` for the `args:` and `hookscript:` lines and checks its exit status. Any failure is an error, and the per-VM JSON it wrote first is restored or removed.

## What to do

```console
$ lamboot-pve-setup setup 100
```

The usual causes are a cluster without quorum, which makes `/etc/pve` read-only, or a configuration locked by a running task. Check the cluster, then run `setup` again:

## What the tool won't do for you

`setup` changes a VM only through that one `qm set`, and never starts or stops it.

## Related findings

- [`pve.teardown.qm_set_failed`](pve.teardown.qm_set_failed.md)
- [`pve.setup.vm_running`](pve.setup.vm_running.md)
