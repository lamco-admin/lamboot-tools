# pve.integration.hookscript_chained

<!-- finding-meta
{"id": "pve.integration.hookscript_chained", "kind": "finding", "title": "Hookscript attached through the hook dispatcher: <value>", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_integration", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.integration.hookscript_chained/", "needs_review": false}
-->

LamBoot's hookscript runs behind the Lamco hook dispatcher, which holds the VM's one hookscript slot. This counts as attached.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_integration`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Hookscript attached through the hook dispatcher: <value>` | `The dispatcher's recorded previous hookscript is LamBoot's, so LamBoot's hook runs behind it.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The `hookscript:` line ends in `lamco-hook-dispatcher.pl`, and `/etc/pve/lamco/vms/<vmid>.cfg` has a `prior_hookscript:` line that ends in `lamboot-hookscript.pl`. Nothing else of that file is read or written.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

`setup` can't register LamBoot in the dispatcher's state, and `teardown` leaves the dispatcher alone.

## Related findings

- [`pve.integration.hookscript_attached`](pve.integration.hookscript_attached.md)
- [`pve.integration.hookscript_other`](pve.integration.hookscript_other.md)
