# diff.new_preflight

<!-- finding-meta
{"id": "diff.new_preflight", "kind": "finding", "title": "New preflight issue(s) appeared", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "audit", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/diff.new_preflight/", "needs_review": false}
-->

The comparison boot has more preflight issues than the baseline.

## Facts

- Tool: `lamboot-inspect`
- Category: `audit`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot_inspect/audit_ext.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `New preflight issue(s) appeared` | `preflight_issue count <na> -> <nb>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`diff` compares preflight_issue counts. A rise is an error.

## What to do

```console
$ lamboot-inspect diagnose
```

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`boot.preflight_issue`](boot.preflight_issue.md)
- [`diff.boot_regressed`](diff.boot_regressed.md)
