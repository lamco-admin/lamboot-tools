# fleet.audit.summary

<!-- finding-meta
{"id": "fleet.audit.summary", "kind": "finding", "title": "Audit: <total> VM(s), <bios> BIOS, <uefi> UEFI, <ready_n> ready to convert", "tool": "lamboot-pve-fleet", "tools": ["lamboot-pve-fleet"], "category": "fleet_audit", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/fleet.audit.summary/", "needs_review": false}
-->

The audit's totals: VMs, how many are BIOS and UEFI, and how many are ready to convert.

## Facts

- Tool: `lamboot-pve-fleet`
- Category: `fleet_audit`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-fleet`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Audit: <total> VM(s), <bios> BIOS, <uefi> UEFI, <ready_n> ready to convert` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

Counted from the rows after the tag and VMID filters.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-pve-fleet changes a VM only when you run a subcommand that sets one up.

## Related findings

- [`fleet.audit.VMID.migration`](fleet.audit.VMID.migration.md)
