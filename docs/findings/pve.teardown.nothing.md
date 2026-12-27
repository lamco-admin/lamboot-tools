# pve.teardown.nothing

<!-- finding-meta
{"id": "pve.teardown.nothing", "kind": "finding", "title": "VM <OPT_VMID> has no LamBoot integration to remove", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_teardown", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.teardown.nothing/", "needs_review": false}
-->

`teardown` found nothing of LamBoot's to remove from the VM, so it changed nothing.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_teardown`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `VM <OPT_VMID> has no LamBoot integration to remove` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`teardown` looks for a `-fw_cfg` segment of ours in `args:` and for our hookscript. When neither is there it reports this and exits 3.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

A hookscript that isn't LamBoot's is never removed.

## Related findings

- [`pve.teardown.complete`](pve.teardown.complete.md)
- [`pve.setup.already_done`](pve.setup.already_done.md)
