# fleet.report.vm

<!-- finding-meta
{"id": "fleet.report.vm", "kind": "finding", "title": "VM <vmid> (<name>)", "tool": "lamboot-pve-fleet", "tools": ["lamboot-pve-fleet"], "category": "fleet_report", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/fleet.report.vm/", "needs_review": false}
-->

One VM's entry in the fleet report.

## Facts

- Tool: `lamboot-pve-fleet`
- Category: `fleet_report`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-fleet`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `VM <vmid> (<name>)` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`report` emits one info finding per VM, reading its per-VM JSON file when there is one.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`fleet.report.generated`](fleet.report.generated.md)
