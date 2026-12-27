# lamboot.kernel_install_plugin

<!-- finding-meta
{"id": "lamboot.kernel_install_plugin", "kind": "finding", "title": "kernel-install plugin installed", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "lamboot", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/lamboot.kernel_install_plugin/", "needs_review": false}
-->

Says whether LamBoot's kernel-install plugin (90-lamboot.install) is installed, so that new kernels get boot entries on update.

## Facts

- Tool: `lamboot-diagnose`
- Category: `lamboot`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `kernel-install plugin installed` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan checks for /usr/lib/kernel/install.d/90-lamboot.install on the scanned system. Present is info. Absent emits nothing.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`bls.kernel_coverage`](bls.kernel_coverage.md)
