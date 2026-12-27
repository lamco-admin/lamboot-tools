# fleet.inventory.summary

<!-- finding-meta
{"id": "fleet.inventory.summary", "kind": "finding", "title": "Inventory: <total> VM(s)", "tool": "lamboot-pve-fleet", "tools": ["lamboot-pve-fleet"], "category": "fleet", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/fleet.inventory.summary/", "needs_review": false}
-->

The totals of the fleet inventory: how many VMs are fully set up, partial, not set up or not applicable.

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
| info | pass | `Inventory: <total> VM(s)` | `<full> full, <partial> partial, <not_set_up> not set up, <not_applicable> not applicable` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`lamboot-pve-fleet inventory` classifies every VM on the host. Info.

## What to do

```console
$ lamboot-pve-fleet inventory
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`fleet.status.integration`](fleet.status.integration.md)
- [`fleet.vm.VMID.integration`](fleet.vm.VMID.integration.md)
