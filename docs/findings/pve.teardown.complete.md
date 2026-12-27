# pve.teardown.complete

<!-- finding-meta
{"id": "pve.teardown.complete", "kind": "finding", "title": "VM <OPT_VMID> integration removed", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_teardown", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.teardown.complete/", "needs_review": false}
-->

`teardown` removed the integration from the VM. The per-VM JSON file stays for forensic use.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_teardown`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `VM <OPT_VMID> integration removed` | `Per-VM JSON at <STATE_DIR>/<OPT_VMID>.json left for forensic use.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool removed the args entry and the hookscript. Info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-pve-setup changes a VM only when you run `setup` or `teardown` for that VM.

## Related findings

- [`pve.setup.complete`](pve.setup.complete.md)
