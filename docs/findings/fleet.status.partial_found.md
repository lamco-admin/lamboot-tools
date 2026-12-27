# fleet.status.partial_found

<!-- finding-meta
{"id": "fleet.status.partial_found", "kind": "finding", "title": "<partial> VM(s) partially set up", "tool": "lamboot-pve-fleet", "tools": ["lamboot-pve-fleet"], "category": "fleet", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/fleet.status.partial_found/", "needs_review": false}
-->

Some VMs are partly set up: some components are present and others are missing.

## Facts

- Tool: `lamboot-pve-fleet`
- Category: `fleet`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `pve/tools/lamboot-pve-fleet`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `<partial> VM(s) partially set up` | `Integration drift — some components present, others missing. Run 'lamboot-pve-fleet setup --all' to repair.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status` counts the VMs in the partial state. Any is a warning.

## What to do

The tool's suggestion: `Repair partial setups.`

```console
$ sudo lamboot-pve-fleet setup --all
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`fleet.status.integration`](fleet.status.integration.md)
- [`pve.integration.fw_cfg_missing`](pve.integration.fw_cfg_missing.md)
