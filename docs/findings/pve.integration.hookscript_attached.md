# pve.integration.hookscript_attached

<!-- finding-meta
{"id": "pve.integration.hookscript_attached", "kind": "finding", "title": "Hookscript attached: <value>", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_integration", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.integration.hookscript_attached/", "needs_review": false}
-->

The LamBoot hookscript is attached to the VM.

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
| info | pass | `Hookscript attached: <value>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`check` reads the VM's hookscript setting. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`pve.integration.hookscript_missing`](pve.integration.hookscript_missing.md)
