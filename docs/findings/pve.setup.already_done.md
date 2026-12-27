# pve.setup.already_done

<!-- finding-meta
{"id": "pve.setup.already_done", "kind": "finding", "title": "VM <OPT_VMID> is already fully set up", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_setup", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.setup.already_done/", "needs_review": false}
-->

The VM is already fully set up, so `setup` changed nothing.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_setup`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `VM <OPT_VMID> is already fully set up` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`setup` found the fw_cfg entry, the hookscript and the JSON file all in place. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-pve-setup changes a VM only when you run `setup` or `teardown` for that VM.

## Related findings

- [`pve.setup.complete`](pve.setup.complete.md)
