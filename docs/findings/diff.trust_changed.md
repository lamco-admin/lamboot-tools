# diff.trust_changed

<!-- finding-meta
{"id": "diff.trust_changed", "kind": "finding", "title": "Boot trust posture changed", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "audit", "severities": ["error", "warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/diff.trust_changed/", "needs_review": false}
-->

The boot trust posture changed between the baseline and the comparison: the verified_via value differs.

## Facts

- Tool: `lamboot-inspect`
- Category: `audit`
- Severities it can have: error, warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot_inspect/audit_ext.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning/error | warn | `Boot trust posture changed` | `verified_via: <value> -> <value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`diff` compares verified_via. A downgrade, for example shim_mok to degraded_trust_sb_off, is an error; any other change is a warning.

## What to do

The tool's suggestion: `A downgrade (e.g. shim_mok -> degraded_trust_sb_off) means Secure Boot verification was lost since the baseline boot — investigate.`

```console
$ lamboot-inspect diff --from OLD.json --to NEW.json
```

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`diff.kernel_changed`](diff.kernel_changed.md)
- [`trust.sb_off`](trust.sb_off.md)
