# pve_migrate.cluster.no_quorum

<!-- finding-meta
{"id": "pve_migrate.cluster.no_quorum", "kind": "finding", "title": "VM <1>: this node has no quorum", "tool": "lamboot-pve-migrate", "tools": ["lamboot-pve-migrate"], "category": "cluster", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve_migrate.cluster.no_quorum/", "needs_review": false}
-->

A step that changes a VM's configuration or power state met a node without quorum, where `/etc/pve` is read-only.

## Facts

- Tool: `lamboot-pve-migrate`
- Category: `cluster`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `pve/tools/lamboot-pve-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `VM <1>: this node has no quorum` | `<PVE_NO_QUORUM_TEXT> <left> Check with: pvecm status` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`pvecm status` says the node isn't quorate, or can't reach corosync. `snapshot`, `prep-uefi`, `finalize-uefi`, `rollback` and `run` stop before their first change and exit 1. A dry run prints its plan and exits 1, as the real run would. The verify step of `run` only reads and isn't stopped.

## What to do

```console
$ lamboot-pve-migrate run 100 --resume
```

Restore quorum (`pvecm status` shows the votes), then run the command again. A `run` in progress continues where it was:

## What the tool won't do for you

It never changes the cluster's quorum.

## Related findings

- [`pve.setup.qm_set_failed`](pve.setup.qm_set_failed.md)
- [`pve_migrate.run.stopped`](pve_migrate.run.stopped.md)
