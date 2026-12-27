# vm.type

<!-- finding-meta
{"id": "vm.type", "kind": "finding", "title": "Virtualization check skipped (offline)", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "vm", "severities": ["info"], "statuses": ["pass", "skip"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/vm.type/", "needs_review": false}
-->

Names the virtualization the system runs under, or none on hardware.

## Facts

- Tool: `lamboot-diagnose`
- Category: `vm`
- Severities it can have: info
- Statuses it can have: pass, skip
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `Virtualization check skipped (offline)` | `the hypervisor and LamBoot's state are facts of a running system` |
| info | pass | `Virtualization: <virt>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan runs systemd-detect-virt. The result is context for other findings, so it's always info. With --offline it's a skip, because the hypervisor is a fact of a running system.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`vm.lamboot_state`](vm.lamboot_state.md)
