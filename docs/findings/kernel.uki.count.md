# kernel.uki.count

<!-- finding-meta
{"id": "kernel.uki.count", "kind": "finding", "title": "<DIAG_UKI_PATHS> UKI(s) in ESP", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "kernel", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/kernel.uki.count/", "needs_review": false}
-->

Counts the unified kernel images (single EFI files that bundle kernel, initramfs and command line) on the ESP.

## Facts

- Tool: `lamboot-diagnose`
- Category: `kernel`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `<DIAG_UKI_PATHS> UKI(s) in ESP` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan lists the *.efi files under EFI/Linux on the ESP. The finding appears only when there is at least one, and it's always info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`kernel.count`](kernel.count.md)
