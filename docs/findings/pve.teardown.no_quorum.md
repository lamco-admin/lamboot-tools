# pve.teardown.no_quorum

<!-- finding-meta
{"id": "pve.teardown.no_quorum", "kind": "finding", "title": "<DRY_QUORUM_TITLE>", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_teardown", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.teardown.no_quorum/", "needs_review": false}
-->

A dry run of `teardown` on a node without quorum: the real run would fail, because `/etc/pve` is read-only.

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
| error | fail | `<DRY_QUORUM_TITLE>` | `<PVE_NO_QUORUM_TEXT> Check with: pvecm status` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`pvecm status` says the node isn't quorate, or can't reach corosync. The dry run prints its plan and exits 1, as the real run would.

## What to do

```console
$ lamboot-pve-setup teardown 100
```

Restore quorum (`pvecm status` shows the votes), then run it again:

## What the tool won't do for you

It never changes the cluster's quorum.

## Related findings

- [`pve.teardown.qm_set_failed`](pve.teardown.qm_set_failed.md)
