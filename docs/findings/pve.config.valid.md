# pve.config.valid

<!-- finding-meta
{"id": "pve.config.valid", "kind": "finding", "title": "<value> passes the schema 1 rules", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_config", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.config.valid/", "needs_review": false}
-->

The fleet.toml passes every rule of the schema.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_config`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `<value> passes the schema 1 rules` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`--check` runs the validation rules of the toolkit spec's Appendix C and found no violation.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-pve-setup changes a VM only when you run `setup` or `teardown` for that VM.

## Related findings

- [`pve.config.violation`](pve.config.violation.md)
