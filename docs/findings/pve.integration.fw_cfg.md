# pve.integration.fw_cfg

<!-- finding-meta
{"id": "pve.integration.fw_cfg", "kind": "finding", "title": "fw_cfg integration present", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_integration", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.integration.fw_cfg/", "needs_review": false}
-->

The VM's arguments hold the LamBoot fw_cfg entry.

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
| info | pass | `fw_cfg integration present` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`check` reads the VM's args and looks for the fw_cfg name. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`pve.integration.fw_cfg_missing`](pve.integration.fw_cfg_missing.md)
