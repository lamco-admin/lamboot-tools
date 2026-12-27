# fleet.setup.no_match

<!-- finding-meta
{"id": "fleet.setup.no_match", "kind": "finding", "title": "No VMs match filter", "tool": "lamboot-pve-fleet", "tools": ["lamboot-pve-fleet"], "category": "fleet", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/fleet.setup.no_match/", "needs_review": false}
-->

No VMs matched the filter you gave, so `setup` did nothing.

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
| info | pass | `No VMs match filter` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`setup` applies --vmid, --tag and --exclude to the VM list. An empty result is info.

## What to do

```console
$ lamboot-pve-fleet inventory
```

## What the tool won't do for you

lamboot-pve-fleet changes a VM only when you run a subcommand that sets one up.

## Related findings

- [`fleet.setup.summary`](fleet.setup.summary.md)
