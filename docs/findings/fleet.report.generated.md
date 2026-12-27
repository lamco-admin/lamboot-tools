# fleet.report.generated

<!-- finding-meta
{"id": "fleet.report.generated", "kind": "finding", "title": "Fleet report generated", "tool": "lamboot-pve-fleet", "tools": ["lamboot-pve-fleet"], "category": "fleet_report", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/fleet.report.generated/", "needs_review": false}
-->

The fleet report was generated.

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
| info | pass | `Fleet report generated` | `Use --json for machine-consumable output.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`report` finished. Info. Use --json for machine-readable output.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`fleet.report.vm`](fleet.report.vm.md)
