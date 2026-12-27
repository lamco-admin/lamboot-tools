# fleet.status.integration

<!-- finding-meta
{"id": "fleet.status.integration", "kind": "finding", "title": "<full> fully set up, <partial> partial, <not_set_up> not set up, <not_applicable> not applicable", "tool": "lamboot-pve-fleet", "tools": ["lamboot-pve-fleet"], "category": "fleet", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/fleet.status.integration/", "needs_review": false}
-->

The counts of VMs by integration state.

## Facts

- Tool: `lamboot-pve-fleet`
- Category: `fleet`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-fleet`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `<full> fully set up, <partial> partial, <not_set_up> not set up, <not_applicable> not applicable` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status` classifies the VMs and counts them. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`fleet.status.partial_found`](fleet.status.partial_found.md)
