# pve_migrate.snapshot.exists

<!-- finding-meta
{"id": "pve_migrate.snapshot.exists", "kind": "finding", "title": "Snapshot '<SNAP_NAME>' already exists", "tool": "lamboot-pve-migrate", "tools": ["lamboot-pve-migrate"], "category": "snapshot", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.9.1", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve_migrate.snapshot.exists/", "needs_review": false}
-->

A snapshot with that name already exists, so the tool didn't make another.

## Facts

- Tool: `lamboot-pve-migrate`
- Category: `snapshot`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-migrate`
- Since: 0.9.1

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Snapshot '<SNAP_NAME>' already exists` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`snapshot` lists the VM's snapshots and finds the name. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-pve-migrate acts only on the VM you name.

## Related findings

- [`pve_migrate.prep.done`](pve_migrate.prep.done.md)
