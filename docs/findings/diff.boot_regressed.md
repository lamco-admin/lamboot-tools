# diff.boot_regressed

<!-- finding-meta
{"id": "diff.boot_regressed", "kind": "finding", "title": "Comparison boot did not complete a native image load", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "audit", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/diff.boot_regressed/", "needs_review": false}
-->

The comparison boot didn't load a native image although the baseline boot did.

## Facts

- Tool: `lamboot-inspect`
- Category: `audit`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot_inspect/audit_ext.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Comparison boot did not complete a native image load` | `the baseline boot loaded a kernel (image_loaded_native); the comparison did not` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`lamboot-inspect diff` compares two trust logs. A baseline with image_loaded_native and a comparison without is an error.

## What to do

The tool's suggestion: `The boot regressed since the baseline — inspect the comparison boot's failures.`

```console
$ lamboot-inspect diagnose
```

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`diff.new_preflight`](diff.new_preflight.md)
- [`diff.trust_changed`](diff.trust_changed.md)
