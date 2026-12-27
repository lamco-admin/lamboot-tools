# pve.teardown.qm_set_failed

<!-- finding-meta
{"id": "pve.teardown.qm_set_failed", "kind": "finding", "title": "qm set failed on VM <OPT_VMID>; the integration is still in place", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_teardown", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.teardown.qm_set_failed/", "needs_review": false}
-->

`teardown` couldn't change the VM: its one `qm set` call failed, so nothing was removed.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_teardown`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `qm set failed on VM <OPT_VMID>; the integration is still in place` | `<value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`teardown` runs a single `qm set --delete` and checks its exit status. Any failure is an error.

## What to do

```console
$ lamboot-pve-setup teardown 100
```

Check the cluster for quorum and for a task holding the VM's lock, then run it again:

## What the tool won't do for you

`teardown` leaves the per-VM JSON files in place, as documented, and never stops the VM.

## Related findings

- [`pve.setup.qm_set_failed`](pve.setup.qm_set_failed.md)
