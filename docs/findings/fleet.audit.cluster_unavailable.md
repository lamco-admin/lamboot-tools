# fleet.audit.cluster_unavailable

<!-- finding-meta
{"id": "fleet.audit.cluster_unavailable", "kind": "finding", "title": "The cluster's VM list isn't available through pvesh", "tool": "lamboot-pve-fleet", "tools": ["lamboot-pve-fleet"], "category": "fleet", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/fleet.audit.cluster_unavailable/", "needs_review": false}
-->

`audit --cluster` couldn't get the cluster's VM list through `pvesh`.

## Facts

- Tool: `lamboot-pve-fleet`
- Category: `fleet`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `pve/tools/lamboot-pve-fleet`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `The cluster's VM list isn't available through pvesh` | `pvesh get /cluster/resources failed. It needs a quorate cluster and root on a Proxmox node.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`pvesh get /cluster/resources --type vm` failed or didn't print a list. It needs a quorate cluster and root on a Proxmox node.

## What to do

The tool's suggestion: `Check the cluster with pvecm status, or audit one node without --cluster.`

```console
$ lamboot-pve-fleet audit
```

Check the cluster, or audit one node without `--cluster`:

## What the tool won't do for you

The tool doesn't use ssh to reach other nodes.
