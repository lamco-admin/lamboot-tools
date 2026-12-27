# diff.kernel_changed

<!-- finding-meta
{"id": "diff.kernel_changed", "kind": "finding", "title": "Loaded kernel changed", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "audit", "severities": ["info"], "statuses": ["info"], "remediation": "none", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/diff.kernel_changed/", "needs_review": false}
-->

The loaded kernel's hash changed between the baseline and the comparison.

## Facts

- Tool: `lamboot-inspect`
- Category: `audit`
- Severities it can have: info
- Statuses it can have: info
- Emitted from: `tools/lamboot_inspect/audit_ext.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | info | `Loaded kernel changed` | `sha256 <value>… -> <value>…` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`diff` compares the hashes. A change is info: kernels change with updates.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`audit.kernel_mismatch`](audit.kernel_mismatch.md)
