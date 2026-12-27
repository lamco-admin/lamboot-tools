# pve.integration.json_file

<!-- finding-meta
{"id": "pve.integration.json_file", "kind": "finding", "title": "Per-VM JSON file present: <want_file>", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_integration", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.integration.json_file/", "needs_review": false}
-->

The per-VM JSON file the hookscript reads exists.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_integration`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Per-VM JSON file present: <want_file>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`check` looks for the file in the state directory. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`pve.integration.json_file_missing`](pve.integration.json_file_missing.md)
