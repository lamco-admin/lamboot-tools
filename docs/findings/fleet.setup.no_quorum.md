# fleet.setup.no_quorum

<!-- finding-meta
{"id": "fleet.setup.no_quorum", "kind": "finding", "title": "This node has no quorum", "tool": "lamboot-pve-fleet", "tools": ["lamboot-pve-fleet"], "category": "fleet", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/fleet.setup.no_quorum/", "needs_review": false}
-->

`setup` for the fleet started on a node without quorum, so no VM's configuration can change.

## Facts

- Tool: `lamboot-pve-fleet`
- Category: `fleet`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `pve/tools/lamboot-pve-fleet`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `This node has no quorum` | `<PVE_NO_QUORUM_TEXT> The setup of a VM fails until the node has quorum. Check with: pvecm status` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`pvecm status` says the node isn't quorate, or can't reach corosync. Said once, before the VMs. Each VM that needs a change then fails with the same reason.

## What to do

```console
$ lamboot-pve-fleet setup --all
```

Restore quorum (`pvecm status` shows the votes), then run it again:

## What the tool won't do for you

It never changes the cluster's quorum.

## Related findings

- [`fleet.setup.summary`](fleet.setup.summary.md)
- [`pve.setup.qm_set_failed`](pve.setup.qm_set_failed.md)
