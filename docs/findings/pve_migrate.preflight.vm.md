# pve_migrate.preflight.vm

<!-- finding-meta
{"id": "pve_migrate.preflight.vm", "kind": "finding", "title": "VM <vmid> is on node <node>, not this one", "tool": "lamboot-pve-migrate", "tools": ["lamboot-pve-migrate"], "category": "preflight", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve_migrate.preflight.vm/", "needs_review": false}
-->

The VM isn't on this node, doesn't exist, or `qm` couldn't read it. The finding's title says which: `VM <vmid> is on node <node>, not this one`, `VM <vmid> not found` or `qm can't read VM <vmid>`.

## Facts

- Tool: `lamboot-pve-migrate`
- Category: `preflight`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `pve/tools/lamboot-pve-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `VM <vmid> is on node <node>, not this one` | `qm only reads a guest of the node it runs on, and the guest agent is reached from there. Run lamboot-pve-migrate preflight <vmid> on <node>.` |
| error | fail | `VM <vmid> not found` |  |
| error | fail | `qm can't read VM <vmid>` | `<value>. On a Proxmox host qm needs root, and a quorum.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`preflight` asks `qm status`. When that says the VM doesn't exist, the tool asks the cluster (`pvesh get /cluster/resources`) which node holds it. A VM on another node gets the first title and `preflight` exits 6, because `qm` only reads a guest of the node it runs on and the guest agent is reached from there. A VM the cluster doesn't know is `not found` and exits 4. A `qm` that fails for another reason, usually a cluster without quorum or a user that isn't root, gets the third title and exits 4.

## What to do

```console
$ lamboot-pve-migrate preflight <vmid>
$ lamboot-pve-fleet audit --cluster
```

When the title names a node, run the same command on that node:

When the VM isn't found anywhere, check the number:

When `qm` can't read it, run as root on a node with a quorum (`pvecm status`).

## What the tool won't do for you

The tool never moves a guest between nodes and never connects to another node for you.

## Related findings

- [`pve_migrate.preflight.firmware`](pve_migrate.preflight.firmware.md)
