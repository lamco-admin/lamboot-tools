# fleet.setup.summary

<!-- finding-meta
{"id": "fleet.setup.summary", "kind": "finding", "title": "Fleet setup: <FLEET_SUCCESS> succeeded, <FLEET_FAILED> failed, <FLEET_SKIPPED> skipped", "tool": "lamboot-pve-fleet", "tools": ["lamboot-pve-fleet"], "category": "fleet", "severities": ["error", "info"], "statuses": ["fail", "pass"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/fleet.setup.summary/", "needs_review": false}
-->

The result of a fleet setup: how many VMs succeeded, failed and were skipped.

## Facts

- Tool: `lamboot-pve-fleet`
- Category: `fleet`
- Severities it can have: error, info
- Statuses it can have: fail, pass
- Emitted from: `pve/tools/lamboot-pve-fleet`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error/info | fail/pass | `Fleet setup: <FLEET_SUCCESS> succeeded, <FLEET_FAILED> failed, <FLEET_SKIPPED> skipped` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`setup` counts per-VM results. Info when none failed, an error when any did. Without --continue-on-error the run stops at the first failure, except in a dry run on a node without quorum.

## What to do

```console
$ lamboot-pve-fleet status
```

## What the tool won't do for you

lamboot-pve-fleet changes a VM only when you run a subcommand that sets one up.

## Related findings

- [`fleet.status.partial_found`](fleet.status.partial_found.md)
