# bootloader.layout

<!-- finding-meta
{"id": "bootloader.layout", "kind": "finding", "title": "Boot layout: <loaders>", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "bootloader", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/bootloader.layout/", "needs_review": false}
-->

A summary of the boot layout the scan worked out: which loaders are present and where kernels come from (the /boot directory, BLS entries, UKIs on the ESP).

## Facts

- Tool: `lamboot-diagnose`
- Category: `bootloader`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Boot layout: <loaders>` | `Kernels come from: <sources>. ESP at <DIAG_ESP_MOUNT>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan builds the layout once and every kernel, BLS and bootloader check reads it. The finding is always info and it never changes the exit code.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`kernel.count`](kernel.count.md)
- [`bls.count`](bls.count.md)
